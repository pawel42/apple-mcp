/// Name and version of an MCP client or server.
public struct Implementation: Codable, Sendable, Equatable {
    public let name: String
    public let title: String?
    public let version: String

    public init(name: String, title: String? = nil, version: String) {
        self.name = name
        self.title = title
        self.version = version
    }
}

struct InitializeParams: Decodable {
    let protocolVersion: String?
}

struct InitializeResult: Encodable {
    let protocolVersion: String
    let capabilities: ServerCapabilities
    let serverInfo: Implementation
    let instructions: String?
}

/// This server offers tools only, and its tool list never changes while it runs.
struct ServerCapabilities: Encodable {
    struct Tools: Encodable {
        let listChanged = false
    }

    let tools = Tools()
}
