import MCPCore
import RemindersCore

struct ListListsTool: TypedTool {
    struct Input: Decodable, Sendable {}

    struct Output: Encodable, Sendable {
        let lists: [ListOutput]
    }

    let lists: any ReminderListRepository

    let definition = ToolDefinition(
        name: "list_lists",
        title: "List reminder lists",
        description: """
            List all reminder lists with their ids, sections, number of open reminders and account. \
            The default list (where new reminders go) is marked.
            """,
        inputSchema: JSONSchema.object([:]),
        annotations: .readOnly
    )

    func run(_ input: Input) async throws -> Output {
        Output(lists: try await lists.lists().map(ListOutput.init))
    }
}
