import AppleMCPKit
import Foundation

@testable import RemindersCore

enum Fixtures {
    static let berlin = TimeZone(identifier: "Europe/Berlin") ?? .gmt

    static func date(_ text: String) -> DateOrDateTime? {
        DateOrDateTime(iso8601: text, timeZone: berlin)
    }

    static func instant(_ text: String) -> Date {
        date(text)?.startDate(in: berlin) ?? .distantPast
    }

    static func reminder(
        _ id: String,
        title: String? = nil,
        list: String = "inbox",
        due: String? = nil,
        completed: String? = nil,
        priority: ReminderPriority = .none,
        tags: [String] = [],
        flagged: Bool = false,
        parent: String? = nil,
        notes: String? = nil,
        created: String? = nil
    ) -> Reminder {
        Reminder(
            id: id,
            title: title ?? id,
            notes: notes,
            listID: list,
            listName: list.capitalized,
            isCompleted: completed != nil,
            completionDate: completed.map(instant),
            due: due.flatMap(date),
            priority: priority,
            creationDate: created.map(instant),
            isFlagged: flagged,
            tags: tags,
            parentID: parent
        )
    }
}
