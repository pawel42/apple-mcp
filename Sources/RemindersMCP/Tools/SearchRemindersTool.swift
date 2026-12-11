import Foundation
import MCPCore
import RemindersCore

struct SearchRemindersTool: TypedTool {
    static let defaultLimit = 50
    static let maximumLimit = 200

    struct Input: Decodable, Sendable {
        var view: String?
        var lists: [String]?
        var status: String?
        var query: String?
        var tags: [String]?
        var flagged: Bool?
        var priority: String?
        var dueFrom: String?
        var dueTo: String?
        var completedFrom: String?
        var completedTo: String?
        var parent: String?
        var sort: String?
        var limit: Int?
        var offset: Int?
    }

    struct Output: Encodable, Sendable {
        let reminders: [ReminderOutput]
        let total: Int
        var nextOffset: Int?
    }

    let reminders: any ReminderRepository
    let timeZone: TimeZone

    let definition = ToolDefinition(
        name: "search_reminders",
        title: "Search reminders",
        description: """
            Find reminders. With no arguments it returns open reminders in every list, soonest due first. \
            'view' gives the Reminders app's smart lists. All filters combine. Results are summaries with \
            notes shortened; use get_reminders for full details and subtask ids. When next_offset is present, \
            pass it as offset to get the next page.
            """,
        inputSchema: JSONSchema.object([
            "view": JSONSchema.string(
                "today: due today or overdue; scheduled: has a due date; flagged; overdue. Implies status open.",
                oneOf: ReminderQuery.View.allCases.map(\.rawValue)
            ),
            "lists": JSONSchema.array(of: JSONSchema.string("List name or id."), "Only these lists."),
            "status": JSONSchema.string("Default open.", oneOf: ReminderQuery.Status.allCases.map(\.rawValue)),
            "query": JSONSchema.string("Text to find in titles and notes, ignoring case and accents."),
            "tags": JSONSchema.array(of: JSONSchema.string("A tag."), "Reminders with any of these tags."),
            "flagged": JSONSchema.boolean("Only flagged (true) or unflagged (false) reminders."),
            "priority": FieldSchemas.priority,
            "due_from": FieldSchemas.date("Due on or after"),
            "due_to": FieldSchemas.date("Due on or before (a day includes all of it)"),
            "completed_from": FieldSchemas.date("Completed on or after"),
            "completed_to": FieldSchemas.date("Completed on or before"),
            "parent": JSONSchema.string("Only subtasks of this reminder id."),
            "sort": JSONSchema.string(
                "Order. Default due (soonest first, undated last), or completed when status is completed.",
                oneOf: ReminderQuery.Sort.allCases.map(\.rawValue)
            ),
            "limit": JSONSchema.integer(
                "Most results to return. Default \(defaultLimit).", minimum: 1, maximum: maximumLimit),
            "offset": JSONSchema.integer("Results to skip, for paging.", minimum: 0),
        ]),
        annotations: .readOnly
    )

    func run(_ input: Input) async throws -> Output {
        let limit = input.limit ?? Self.defaultLimit
        guard (1...Self.maximumLimit).contains(limit) else {
            throw ToolError("'limit' must be 1 to \(Self.maximumLimit).")
        }
        let offset = input.offset ?? 0
        guard offset >= 0 else { throw ToolError("'offset' can't be negative.") }
        let query = ReminderQuery(
            view: try Wire.choice(input.view, "view"),
            lists: input.lists ?? [],
            status: try Wire.choice(input.status, "status") ?? .open,
            text: input.query,
            tags: input.tags ?? [],
            isFlagged: input.flagged,
            priority: try Wire.choice(input.priority, "priority"),
            dueFrom: try Wire.date(input.dueFrom, "due_from", timeZone: timeZone),
            dueTo: try Wire.date(input.dueTo, "due_to", timeZone: timeZone),
            completedFrom: try Wire.date(input.completedFrom, "completed_from", timeZone: timeZone),
            completedTo: try Wire.date(input.completedTo, "completed_to", timeZone: timeZone),
            parentID: input.parent,
            sort: try Wire.choice(input.sort, "sort"),
            limit: limit,
            offset: offset
        )
        let page = try await reminders.search(query)
        let next = offset + page.reminders.count
        return Output(
            reminders: page.reminders.map { ReminderOutput($0, detail: .summary, timeZone: timeZone) },
            total: page.total,
            nextOffset: next < page.total ? next : nil
        )
    }
}
