/// A tool the server exposes to MCP clients.
public protocol Tool: Sendable {
    var definition: ToolDefinition { get }

    /// Runs the tool. Failures come back as error results rather than thrown errors,
    /// because the model should see them and can often correct its call.
    func call(arguments: JSONValue?) async -> ToolResult
}

/// A tool with typed input and output.
///
/// Arguments are decoded from snake_case JSON into `Input`, and `Output` is encoded back as
/// compact snake_case JSON. Conformers only implement `run(_:)`.
public protocol TypedTool: Tool {
    associatedtype Input: Decodable & Sendable
    associatedtype Output: Encodable & Sendable

    func run(_ input: Input) async throws -> Output
}

extension TypedTool {
    public func call(arguments: JSONValue?) async -> ToolResult {
        let arguments = arguments ?? .object([:])
        if let unknown = JSONSchema.firstUnknownKey(in: arguments, schema: definition.inputSchema) {
            return .error("Invalid arguments: unknown '\(unknown)'. Check the tool's input schema for the right name.")
        }
        let input: Input
        do {
            input = try ToolCoding.decode(Input.self, from: arguments)
        } catch {
            return .error("Invalid arguments: \(ToolCoding.describe(error))")
        }
        do {
            return .text(try ToolCoding.encode(try await run(input)))
        } catch {
            return .error(ToolCoding.describe(error))
        }
    }
}

/// An error whose message is meant for the model as-is.
public struct ToolError: Error, Sendable, Equatable, CustomStringConvertible {
    public let description: String

    public init(_ description: String) {
        self.description = description
    }
}
