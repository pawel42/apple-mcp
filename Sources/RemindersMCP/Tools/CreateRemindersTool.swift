import Foundation
import MCPCore
import RemindersCore

struct CreateRemindersTool: TypedTool {
    struct Input: Decodable, Sendable {
        var reminders: [Item]
    }

    struct Item: Decodable, Sendable {
        var title: String
        var notes: String?
        var list: String?
        var section: String?
        var parent: String?
        var due: String?
        var start: String?
        var priority: String?
        var flagged: Bool?
        var tags: [String]?
        var url: String?
        var alarms: [AlarmInput]?
        var `repeat`: RepeatInput?
        var images: [String]?

        func draft(timeZone: TimeZone) throws -> ReminderDraft {
            let due = try Wire.date(due, "due", timeZone: timeZone)
            if `repeat` != nil, due == nil { throw ToolError("A repeating reminder needs 'due'.") }
            return ReminderDraft(
                title: title,
                list: list,
                notes: notes,
                url: try Wire.url(url, "url"),
                due: due,
                start: try Wire.date(start, "start", timeZone: timeZone),
                priority: try Wire.choice(priority, "priority") ?? .none,
                alarms: try AlarmInput.alarms(alarms ?? [], timeZone: timeZone),
                recurrence: try `repeat`?.rule(timeZone: timeZone),
                isFlagged: flagged ?? false,
                tags: tags ?? [],
                parentID: parent,
                section: section,
                imagePaths: images ?? []
            )
        }
    }

    let reminders: any ReminderRepository
    let timeZone: TimeZone

    let definition = ToolDefinition(
        name: "create_reminders",
        title: "Create reminders",
        description: """
            Create one or more reminders in one call. Without 'list', a reminder goes to the default list, \
            or to its parent's list when 'parent' is given. Returns the new reminders with their ids.
            """,
        inputSchema: JSONSchema.object(
            [
                "reminders": JSONSchema.array(
                    of: JSONSchema.object(
                        [
                            "title": JSONSchema.string("What to do."),
                            "notes": JSONSchema.string("Longer notes."),
                            "list": JSONSchema.string("List name or id."),
                            "section": JSONSchema.string("Section name or id within the list."),
                            "parent": JSONSchema.string(
                                "Id of a top-level reminder to put this under as a subtask."),
                            "due": FieldSchemas.date("When it's due"),
                            "start": FieldSchemas.date("When to start working on it"),
                            "priority": FieldSchemas.priority,
                            "flagged": JSONSchema.boolean("Flag it."),
                            "tags": FieldSchemas.tags,
                            "url": JSONSchema.string("A link, such as https://example.com."),
                            "alarms": FieldSchemas.alarms,
                            "repeat": FieldSchemas.repeatRule,
                            "images": FieldSchemas.images,
                        ],
                        required: ["title"]
                    ),
                    minItems: 1,
                    maxItems: Wire.maximumBatch
                )
            ],
            required: ["reminders"]
        ),
        annotations: .write(destructive: false, idempotent: false)
    )

    func run(_ input: Input) async throws -> WriteOutput {
        let items = try Wire.batch(input.reminders, "reminders")
        var drafts: [ReminderDraft] = []
        for (index, item) in items.enumerated() {
            drafts.append(try Wire.item("reminders", index) { try item.draft(timeZone: timeZone) })
        }
        return WriteOutput(try await reminders.create(drafts), timeZone: timeZone)
    }
}
