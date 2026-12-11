/// A JSON-RPC protocol error, sent when a message can't be processed at all.
///
/// Problems inside a tool (bad arguments, a failed operation) are not protocol errors: tools report
/// them as results with `isError`, so the model can read the message and correct itself.
public struct JSONRPCError: Error, Codable, Sendable, Equatable {
    public let code: Int
    public let message: String

    public init(code: Int, message: String) {
        self.code = code
        self.message = message
    }

    public static let parseError = JSONRPCError(code: -32700, message: "Parse error")
    public static let invalidRequest = JSONRPCError(code: -32600, message: "Invalid request")

    public static func methodNotFound(_ method: String) -> JSONRPCError {
        JSONRPCError(code: -32601, message: "Method not found: \(method)")
    }

    public static func invalidParams(_ message: String) -> JSONRPCError {
        JSONRPCError(code: -32602, message: message)
    }
}
