import Foundation
import MCPCore
import RemindersCore

struct UpdateRemindersTool: TypedTool {
    struct Input: Decodable, Sendable {
        var reminders: [Item]
    }

    /// Fields left out stay as they are; nullable fields set to `null` are cleared.
    struct Item: Decodable, Sendable {
        var id: String
        var title: String?
        var notes: Patch<String>
        var url: Patch<String>
        var due: Patch<String>
        var start: Patch<String>
        var priority: String?
        var completed: Bool?
        var alarms: Patch<[AlarmInput]>
        var `repeat`: Patch<RepeatInput>
        var flagged: Bool?
        var tags: Patch<[String]>
        var addTags: [String]?
        var removeTags: [String]?
        var list: String?
        var section: Patch<String>
        var parent: Patch<String>
        var addImages: [String]?

        enum CodingKeys: String, CodingKey {
            case id, title, notes, url, due, start, priority, completed, alarms, `repeat`, flagged, tags, addTags
            case removeTags, list, section, parent, addImages
        }

        init(from decoder: any Decoder) throws {
            let container = try decoder.container(keyedBy: CodingKeys.self)
            id = try container.decode(String.self, forKey: .id)
            title = try container.decodeIfPresent(String.self, forKey: .title)
            notes = try container.decodePatch(String.self, forKey: .notes)
            url = try container.decodePatch(String.self, forKey: .url)
            due = try container.decodePatch(String.self, forKey: .due)
            start = try container.decodePatch(String.self, forKey: .start)
            priority = try container.decodeIfPresent(String.self, forKey: .priority)
            completed = try container.decodeIfPresent(Bool.self, forKey: .completed)
            alarms = try container.decodePatch([AlarmInput].self, forKey: .alarms)
            `repeat` = try container.decodePatch(RepeatInput.self, forKey: .repeat)
            flagged = try container.decodeIfPresent(Bool.self, forKey: .flagged)
            tags = try container.decodePatch([String].self, forKey: .tags)
            addTags = try container.decodeIfPresent([String].self, forKey: .addTags)
            removeTags = try container.decodeIfPresent([String].self, forKey: .removeTags)
            list = try container.decodeIfPresent(String.self, forKey: .list)
            section = try container.decodePatch(String.self, forKey: .section)
            parent = try container.decodePatch(String.self, forKey: .parent)
            addImages = try container.decodeIfPresent([String].self, forKey: .addImages)
        }

        func update(timeZone: TimeZone) throws -> ReminderUpdate {
            var update = ReminderUpdate(id: id)
            update.title = title
            update.notes = notes.fieldUpdate { $0 }
            update.url = try url.fieldUpdate { try Wire.url($0, "url") }
            update.due = try due.fieldUpdate { try Wire.date($0, "due", timeZone: timeZone) }
            update.start = try start.fieldUpdate { try Wire.date($0, "start", timeZone: timeZone) }
            update.priority = try Wire.choice(priority, "priority")
            update.isCompleted = completed
            update.alarms = try alarms.fieldUpdate { try AlarmInput.alarms($0, timeZone: timeZone) }.replacement(
                clearedTo: [])
            update.recurrence = try `repeat`.fieldUpdate { try $0.rule(timeZone: timeZone) }
            update.isFlagged = flagged
            update.tags = tags.fieldUpdate { $0 }.replacement(clearedTo: [])
            update.addTags = addTags ?? []
            update.removeTags = removeTags ?? []
            update.list = list
            update.section = section.fieldUpdate { $0 }
            update.parentID = parent.fieldUpdate { $0 }
            update.addImagePaths = addImages ?? []
            guard update != ReminderUpdate(id: id) else {
                throw ToolError("Nothing to change: give at least one field besides 'id'.")
            }
            return update
        }
    }

    let reminders: any ReminderRepository
    let timeZone: TimeZone

    let definition = ToolDefinition(
        name: "update_reminders",
        title: "Update reminders",
        description: """
            Change one or more reminders in one call. Only the fields you give change; set a field to null \
            to clear it. Set completed to true to complete a reminder (its subtasks are completed too). \
            'list' moves a reminder (with its subtasks); 'parent' makes it a subtask, and parent null makes \
            it top-level again.
            """,
        inputSchema: JSONSchema.object(
            [
                "reminders": JSONSchema.array(
                    of: JSONSchema.object(
                        [
                            "id": JSONSchema.string("The reminder's id."),
                            "title": JSONSchema.string("New title."),
                            "notes": JSONSchema.nullable(JSONSchema.string("New notes (replaces them).")),
                            "url": JSONSchema.nullable(JSONSchema.string("New link.")),
                            "due": JSONSchema.nullable(FieldSchemas.date("When it's due")),
                            "start": JSONSchema.nullable(FieldSchemas.date("When to start")),
                            "priority": FieldSchemas.priority,
                            "completed": JSONSchema.boolean("Complete (true) or reopen (false)."),
                            "alarms": JSONSchema.nullable(FieldSchemas.alarms),
                            "repeat": JSONSchema.nullable(FieldSchemas.repeatRule),
                            "flagged": JSONSchema.boolean("Flag or unflag."),
                            "tags": JSONSchema.nullable(FieldSchemas.tags),
                            "add_tags": JSONSchema.array(of: JSONSchema.string("A tag."), "Tags to add."),
                            "remove_tags": JSONSchema.array(of: JSONSchema.string("A tag."), "Tags to remove."),
                            "list": JSONSchema.string("Move to this list (name or id)."),
                            "section": JSONSchema.nullable(
                                JSONSchema.string("Section name or id in the reminder's list; null takes it out.")),
                            "parent": JSONSchema.nullable(
                                JSONSchema.string("Id of a top-level reminder to make this a subtask of.")),
                            "add_images": FieldSchemas.images,
                        ],
                        required: ["id"]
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
        var updates: [ReminderUpdate] = []
        for (index, item) in items.enumerated() {
            updates.append(try Wire.item("reminders", index) { try item.update(timeZone: timeZone) })
        }
        return WriteOutput(try await reminders.update(updates), timeZone: timeZone)
    }
}

extension FieldUpdate {
    /// For fields the core models as "replace" (`nil` keeps): a clear becomes `empty`.
    fileprivate func replacement(clearedTo empty: Value) -> Value? {
        switch self {
        case .keep: nil
        case .clear: empty
        case .set(let value): value
        }
    }
}
