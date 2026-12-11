import MCPCore
import RemindersCore

struct SaveSectionTool: TypedTool {
    struct Input: Decodable, Sendable {
        var list: String
        var section: String?
        var name: String
    }

    let lists: any ReminderListRepository

    let definition = ToolDefinition(
        name: "save_section",
        title: "Create or rename a section",
        description: """
            Sections group reminders inside a list. Without 'section', creates one called 'name'; with \
            'section', renames it. Put reminders in a section with the section field of create_reminders \
            or update_reminders.
            """,
        inputSchema: JSONSchema.object(
            [
                "list": JSONSchema.string("Name or id of the list."),
                "section": JSONSchema.string("Name or id of the section to rename. Leave out to create one."),
                "name": JSONSchema.string("The section's (new) name."),
            ],
            required: ["list", "name"]
        ),
        annotations: .write(destructive: false, idempotent: false)
    )

    func run(_ input: Input) async throws -> SectionOutput {
        SectionOutput(try await lists.saveSection(list: input.list, id: input.section, name: input.name))
    }
}
