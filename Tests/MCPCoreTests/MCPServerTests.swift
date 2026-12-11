import Foundation
import Testing

@testable import MCPCore

private struct EchoTool: TypedTool {
    struct Input: Decodable, Sendable {
        var message: String
        var repeatCount: Int?
    }

    struct Output: Encodable, Sendable {
        let echoed: String
    }

    let definition = ToolDefinition(
        name: "echo",
        title: "Echo",
        description: "Echoes a message.",
        inputSchema: JSONSchema.object(
            ["message": JSONSchema.string("Text."), "repeat_count": JSONSchema.integer("Times.", minimum: 1)],
            required: ["message"]
        ),
        annotations: .readOnly
    )

    func run(_ input: Input) async throws -> Output {
        guard !input.message.isEmpty else { throw ToolError("'message' can't be empty.") }
        return Output(echoed: String(repeating: input.message, count: input.repeatCount ?? 1))
    }
}

private struct SlowTool: Tool {
    let definition = ToolDefinition(
        name: "slow",
        title: "Slow",
        description: "Waits until cancelled.",
        inputSchema: JSONSchema.object([:]),
        annotations: .readOnly
    )

    func call(arguments: JSONValue?) async -> ToolResult {
        try? await Task.sleep(for: .seconds(30))
        return .text("finished")
    }
}

struct MCPServerTests {
    private func serve(_ messages: [String]) async throws -> MemoryTransport {
        let server = MCPServer(
            info: Implementation(name: "test", version: "1.0"),
            instructions: "Be nice.",
            tools: [EchoTool(), SlowTool()]
        )
        let transport = MemoryTransport(messages)
        try await server.run(transport: transport)
        return transport
    }

    private func initialize(id: Int, version: String) -> String {
        #"{"jsonrpc":"2.0","id":\#(id),"method":"initialize","params":{"protocolVersion":"\#(version)","capabilities":{},"clientInfo":{"name":"c","version":"1"}}}"#
    }

    @Test func negotiatesTheProtocolVersion() async throws {
        let transport = try await serve([
            initialize(id: 1, version: "2025-06-18"), initialize(id: 2, version: "1999-01-01"),
        ])
        let result = transport.response(id: 1)?["result"]
        #expect(result?["protocolVersion"] == "2025-06-18")
        #expect(result?["serverInfo"]?["name"] == "test")
        #expect(result?["instructions"] == "Be nice.")
        #expect(result?["capabilities"]?["tools"] != nil)
        #expect(transport.response(id: 2)?["result"]?["protocolVersion"] == .string(ProtocolVersion.latest))
    }

    @Test func listsTools() async throws {
        let transport = try await serve([#"{"jsonrpc":"2.0","id":1,"method":"tools/list"}"#])
        guard case .array(let tools)? = transport.response(id: 1)?["result"]?["tools"] else {
            Issue.record("no tools")
            return
        }
        #expect(tools.map { $0["name"] } == ["echo", "slow"])
        #expect(tools.first?["inputSchema"]?["additionalProperties"] == false)
        #expect(tools.first?["annotations"]?["readOnlyHint"] == true)
    }

    @Test func callsToolsWithSnakeCaseArguments() async throws {
        let transport = try await serve([
            #"{"jsonrpc":"2.0","id":1,"method":"tools/call","params":{"name":"echo","arguments":{"message":"ab","repeat_count":2}}}"#
        ])
        let result = transport.response(id: 1)?["result"]
        #expect(result?["isError"] == nil)
        guard case .array(let content)? = result?["content"] else {
            Issue.record("no content")
            return
        }
        #expect(content.first?["text"] == #"{"echoed":"abab"}"#)
    }

    @Test func reportsToolFailuresAsErrorResults() async throws {
        let transport = try await serve([
            #"{"jsonrpc":"2.0","id":1,"method":"tools/call","params":{"name":"echo","arguments":{"message":""}}}"#,
            #"{"jsonrpc":"2.0","id":2,"method":"tools/call","params":{"name":"echo","arguments":{}}}"#,
            #"{"jsonrpc":"2.0","id":3,"method":"tools/call","params":{"name":"echo","arguments":{"mesage":"x"}}}"#,
        ])
        #expect(transport.response(id: 1)?["result"]?["isError"] == true)
        #expect(text(transport.response(id: 2)) == "Invalid arguments: missing 'message'")
        #expect(text(transport.response(id: 3))?.contains("unknown 'mesage'") == true)
    }

    @Test func rejectsUnknownToolsAndMethods() async throws {
        let transport = try await serve([
            #"{"jsonrpc":"2.0","id":1,"method":"tools/call","params":{"name":"nope"}}"#,
            #"{"jsonrpc":"2.0","id":2,"method":"resources/list"}"#,
            #"{"jsonrpc":"2.0","id":3,"method":"ping"}"#,
            "not json",
        ])
        #expect(transport.response(id: 1)?["error"]?["code"] == -32602)
        #expect(transport.response(id: 2)?["error"]?["code"] == -32601)
        #expect(transport.response(id: 3)?["result"] == .object([:]))
        #expect(transport.responses.contains { $0["id"] == .null && $0["error"]?["code"] == -32700 })
    }

    @Test func answersNothingToNotificationsOrCancelledCalls() async throws {
        let transport = try await serve([
            #"{"jsonrpc":"2.0","method":"notifications/initialized"}"#,
            #"{"jsonrpc":"2.0","id":7,"method":"tools/call","params":{"name":"slow"}}"#,
            #"{"jsonrpc":"2.0","method":"notifications/cancelled","params":{"requestId":7}}"#,
        ])
        #expect(transport.responses.isEmpty)
    }

    private func text(_ response: JSONValue?) -> String? {
        guard case .array(let content)? = response?["result"]?["content"] else { return nil }
        return content.first?["text"]?.stringValue
    }
}
