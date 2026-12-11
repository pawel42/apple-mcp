import Foundation
import MCPCore
import RemindersCore

struct GetRemindersTool: TypedTool {
    struct Input: Decodable, Sendable {
        var ids: [String]
    }

    struct Output: Encodable, Sendable {
        let reminders: [ReminderOutput]
    }

    let reminders: any ReminderRepository
    let timeZone: TimeZone

    let definition = ToolDefinition(
        name: "get_reminders",
        title: "Get reminders",
        description: """
            Get the full details of reminders by id: complete notes, subtask ids, alarms, repeat rule, \
            and when each was created and last changed.
            """,
        inputSchema: JSONSchema.object(
            ["ids": JSONSchema.array(of: JSONSchema.string("Reminder id."), minItems: 1, maxItems: Wire.maximumBatch)],
            required: ["ids"]
        ),
        annotations: .readOnly
    )

    func run(_ input: Input) async throws -> Output {
        let found = try await reminders.reminders(ids: try Wire.batch(input.ids, "ids"))
        return Output(reminders: found.map { ReminderOutput($0, detail: .full, timeZone: timeZone) })
    }
}
