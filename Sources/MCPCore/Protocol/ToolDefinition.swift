/// How a tool presents itself in `tools/list`.
public struct ToolDefinition: Encodable, Sendable {
    public let name: String
    public let title: String
    public let description: String
    public let inputSchema: JSONValue
    public let annotations: ToolAnnotations

    public init(
        name: String,
        title: String,
        description: String,
        inputSchema: JSONValue,
        annotations: ToolAnnotations
    ) {
        self.name = name
        self.title = title
        self.description = description
        self.inputSchema = inputSchema
        self.annotations = annotations
    }
}

/// Hints that let clients decide how much confirmation a tool needs, such as auto-approving reads.
public struct ToolAnnotations: Encodable, Sendable, Equatable {
    public let readOnlyHint: Bool
    public let destructiveHint: Bool
    public let idempotentHint: Bool
    /// Always `false` here: these tools only touch data on this Mac.
    public let openWorldHint = false

    /// Reads data and changes nothing.
    public static let readOnly = ToolAnnotations(readOnlyHint: true, destructiveHint: false, idempotentHint: true)

    /// Changes data. `destructive` marks tools that delete; `idempotent` marks ones that are safe to repeat.
    public static func write(destructive: Bool, idempotent: Bool) -> ToolAnnotations {
        ToolAnnotations(readOnlyHint: false, destructiveHint: destructive, idempotentHint: idempotent)
    }

    private init(readOnlyHint: Bool, destructiveHint: Bool, idempotentHint: Bool) {
        self.readOnlyHint = readOnlyHint
        self.destructiveHint = destructiveHint
        self.idempotentHint = idempotentHint
    }

    private enum CodingKeys: String, CodingKey {
        case readOnlyHint, destructiveHint, idempotentHint, openWorldHint
    }
}

struct ToolsListResult: Encodable {
    let tools: [ToolDefinition]
}
