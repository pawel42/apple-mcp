import MCPCore
import RemindersCore

struct ListTagsTool: TypedTool {
    struct Input: Decodable, Sendable {}

    struct Output: Encodable, Sendable {
        struct Tag: Encodable, Sendable {
            let name: String
            let count: Int
        }

        let tags: [Tag]
    }

    let reminders: any ReminderRepository

    let definition = ToolDefinition(
        name: "list_tags",
        title: "List tags",
        description: """
            List the tags on open reminders, most used first, with how many open reminders carry each. \
            Check this before tagging so you reuse existing tags instead of adding near-duplicates.
            """,
        inputSchema: JSONSchema.object([:]),
        annotations: .readOnly
    )

    func run(_ input: Input) async throws -> Output {
        Output(tags: try await reminders.tags().map { Output.Tag(name: $0.name, count: $0.openCount) })
    }
}
