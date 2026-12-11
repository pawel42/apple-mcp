import MCPCore
import RemindersCore

struct DeleteListTool: TypedTool {
    struct Input: Decodable, Sendable {
        var list: String
    }

    struct Output: Encodable, Sendable {
        let deleted: ListOutput
    }

    let lists: any ReminderListRepository

    let definition = ToolDefinition(
        name: "delete_list",
        title: "Delete a list",
        description: """
            Delete a list and every reminder in it, permanently. Confirm with the user first unless they \
            clearly asked for it.
            """,
        inputSchema: JSONSchema.object(
            ["list": JSONSchema.string("Name or id of the list.")],
            required: ["list"]
        ),
        annotations: .write(destructive: true, idempotent: true)
    )

    func run(_ input: Input) async throws -> Output {
        Output(deleted: ListOutput(try await lists.deleteList(input.list)))
    }
}
