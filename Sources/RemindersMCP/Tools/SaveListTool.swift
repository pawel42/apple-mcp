import MCPCore
import RemindersCore

struct SaveListTool: TypedTool {
    struct Input: Decodable, Sendable {
        var list: String?
        var name: String?
        var color: String?
    }

    let lists: any ReminderListRepository

    let definition = ToolDefinition(
        name: "save_list",
        title: "Create or change a list",
        description: """
            Without 'list', creates a list called 'name'. With 'list', renames and/or recolors that list. \
            Returns the list.
            """,
        inputSchema: JSONSchema.object([
            "list": JSONSchema.string("Name or id of the list to change. Leave out to create a list."),
            "name": JSONSchema.string("The list's (new) name."),
            "color": JSONSchema.string(
                "#RRGGBB or one of: red, orange, yellow, green, teal, blue, indigo, purple, pink, brown, gray."),
        ]),
        annotations: .write(destructive: false, idempotent: false)
    )

    func run(_ input: Input) async throws -> ListOutput {
        ListOutput(try await lists.saveList(ListChange(id: input.list, name: input.name, color: input.color)))
    }
}
