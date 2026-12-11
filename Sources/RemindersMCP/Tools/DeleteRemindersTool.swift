import MCPCore
import RemindersCore

struct DeleteRemindersTool: TypedTool {
    struct Input: Decodable, Sendable {
        var ids: [String]
    }

    struct Output: Encodable, Sendable {
        let deleted: Int
    }

    let reminders: any ReminderRepository

    let definition = ToolDefinition(
        name: "delete_reminders",
        title: "Delete reminders",
        description: """
            Delete reminders by id, permanently, together with their subtasks. To finish a reminder, \
            set completed with update_reminders instead. Ids that no longer exist are skipped.
            """,
        inputSchema: JSONSchema.object(
            ["ids": JSONSchema.array(of: JSONSchema.string("Reminder id."), minItems: 1, maxItems: Wire.maximumBatch)],
            required: ["ids"]
        ),
        annotations: .write(destructive: true, idempotent: true)
    )

    func run(_ input: Input) async throws -> Output {
        Output(deleted: try await reminders.delete(ids: try Wire.batch(input.ids, "ids")))
    }
}
