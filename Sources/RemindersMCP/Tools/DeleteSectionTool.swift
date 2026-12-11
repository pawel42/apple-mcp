import MCPCore
import RemindersCore

struct DeleteSectionTool: TypedTool {
    struct Input: Decodable, Sendable {
        var list: String
        var section: String
    }

    struct Output: Encodable, Sendable {
        let deleted: SectionOutput
    }

    let lists: any ReminderListRepository

    let definition = ToolDefinition(
        name: "delete_section",
        title: "Delete a section",
        description: "Delete a section from a list. Its reminders stay in the list, outside any section.",
        inputSchema: JSONSchema.object(
            [
                "list": JSONSchema.string("Name or id of the list."),
                "section": JSONSchema.string("Name or id of the section."),
            ],
            required: ["list", "section"]
        ),
        annotations: .write(destructive: true, idempotent: true)
    )

    func run(_ input: Input) async throws -> Output {
        Output(deleted: SectionOutput(try await lists.deleteSection(list: input.list, section: input.section)))
    }
}
