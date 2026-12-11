import Foundation

/// Diagnostics on standard error, which MCP clients collect into their server logs.
public struct ServerLog: Sendable {
    private let prefix: String

    public init(name: String) {
        prefix = "[\(name)] "
    }

    public func callAsFunction(_ message: String) {
        FileHandle.standardError.write(Data((prefix + message + "\n").utf8))
    }
}
