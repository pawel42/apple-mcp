import Foundation

/// An MCP server offering a fixed set of tools.
///
/// It answers `initialize`, `ping`, `tools/list` and `tools/call`, and honours cancellation.
/// Tool calls run concurrently, so a slow call never holds up pings or cancellations.
public actor MCPServer {
    private let info: Implementation
    private let instructions: String?
    private let definitions: [ToolDefinition]
    private let toolsByName: [String: any Tool]
    private let log: ServerLog
    private let encoder = JSONEncoder()
    private let decoder = JSONDecoder()
    private var inFlight: [RequestID: Task<Void, Never>] = [:]

    public init(info: Implementation, instructions: String? = nil, tools: [any Tool]) {
        self.info = info
        self.instructions = instructions
        definitions = tools.map(\.definition)
        toolsByName = Dictionary(tools.map { ($0.definition.name, $0) }, uniquingKeysWith: { first, _ in first })
        log = ServerLog(name: info.name)
        encoder.outputFormatting = [.withoutEscapingSlashes]
    }

    /// Serves `transport` until the client disconnects, then lets running tool calls finish.
    public func run(transport: some MessageTransport) async throws {
        for try await message in transport.incomingMessages() {
            handle(message, transport: transport)
        }
        for task in inFlight.values {
            await task.value
        }
    }

    // MARK: - Dispatch

    private func handle(_ data: Data, transport: some MessageTransport) {
        let message: InboundMessage
        do {
            message = try decoder.decode(InboundMessage.self, from: data)
        } catch {
            send(ErrorResponse(id: nil, error: .parseError), via: transport)
            return
        }
        // Without a method it is a response, and this server never sends requests.
        guard let method = message.method else { return }
        guard let id = message.id else {
            handleNotification(method, params: message.params)
            return
        }

        switch method {
        case "initialize":
            let version = ProtocolVersion.negotiate(requested: message.params?["protocolVersion"]?.stringValue)
            let result = InitializeResult(
                protocolVersion: version,
                capabilities: ServerCapabilities(),
                serverInfo: info,
                instructions: instructions
            )
            send(ResultResponse(id: id, result: result), via: transport)
        case "ping":
            send(ResultResponse(id: id, result: EmptyResult()), via: transport)
        case "tools/list":
            send(ResultResponse(id: id, result: ToolsListResult(tools: definitions)), via: transport)
        case "tools/call":
            startToolCall(id: id, params: message.params, transport: transport)
        default:
            send(ErrorResponse(id: id, error: .methodNotFound(method)), via: transport)
        }
    }

    private func handleNotification(_ method: String, params: JSONValue?) {
        guard method == "notifications/cancelled", let requestID = params?["requestId"].flatMap(RequestID.init)
        else { return }
        // Per the spec, a cancelled request gets no response.
        inFlight.removeValue(forKey: requestID)?.cancel()
    }

    // MARK: - Tool calls

    private func startToolCall(id: RequestID, params: JSONValue?, transport: some MessageTransport) {
        guard let name = params?["name"]?.stringValue else {
            send(ErrorResponse(id: id, error: .invalidParams("Missing tool name")), via: transport)
            return
        }
        guard let tool = toolsByName[name] else {
            send(ErrorResponse(id: id, error: .invalidParams("Unknown tool: \(name)")), via: transport)
            return
        }
        let arguments = params?["arguments"]
        inFlight[id] = Task {
            let result = await tool.call(arguments: arguments)
            self.finishToolCall(id: id, result: result, transport: transport)
        }
    }

    private func finishToolCall(id: RequestID, result: ToolResult, transport: some MessageTransport) {
        guard inFlight.removeValue(forKey: id) != nil else { return }  // Cancelled meanwhile.
        send(ResultResponse(id: id, result: result), via: transport)
    }

    private func send(_ message: some Encodable, via transport: some MessageTransport) {
        do {
            try transport.send(try encoder.encode(message))
        } catch {
            log("Could not send a message: \(error)")
        }
    }
}

extension RequestID {
    /// Reads an id that arrived inside parameters, such as the `requestId` of a cancellation.
    init?(_ value: JSONValue) {
        switch value {
        case .string(let string): self = .string(string)
        case .number(let number):
            guard let integer = Int64(exactly: number) else { return nil }
            self = .number(integer)
        default: return nil
        }
    }
}
