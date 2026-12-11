/// MCP protocol revisions this server speaks, newest first.
public enum ProtocolVersion {
    public static let supported = ["2025-11-25", "2025-06-18", "2025-03-26", "2024-11-05"]

    public static var latest: String { supported[0] }

    /// The version to answer `initialize` with: the client's if we support it, otherwise our latest.
    /// The client then decides whether it can work with ours.
    static func negotiate(requested: String?) -> String {
        guard let requested, supported.contains(requested) else { return latest }
        return requested
    }
}
