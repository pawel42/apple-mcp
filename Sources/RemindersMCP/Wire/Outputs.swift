import AppleMCPKit
import Foundation
import RemindersCore

/// A reminder as tools return it: empty, false and default values are left out to keep results small.
struct ReminderOutput: Encodable, Sendable {
    enum Detail {
        /// For lists of results: notes shortened, no timestamps.
        case summary
        /// Everything, including subtask ids.
        case full
    }

    static let summaryNotesLength = 200

    let id: String
    let title: String
    let list: String
    var section: String?
    var parent: String?
    var completed: Bool?
    var completedAt: String?
    var due: String?
    var start: String?
    var priority: String?
    var flagged: Bool?
    var tags: [String]?
    var url: String?
    var notes: String?
    var alarms: [AlarmOutput]?
    var `repeat`: RepeatOutput?
    var images: Int?
    var subtasks: [String]?
    var created: String?
    var modified: String?

    init(_ reminder: Reminder, detail: Detail, timeZone: TimeZone) {
        id = reminder.id
        title = reminder.title
        list = reminder.listName
        section = reminder.section?.name
        parent = reminder.parentID
        completed = reminder.isCompleted ? true : nil
        completedAt = Wire.text(reminder.completionDate, timeZone: timeZone)
        due = Wire.text(reminder.due, timeZone: timeZone)
        // EventKit copies the due date into the start date; only report a start that says something.
        start = reminder.start == reminder.due ? nil : Wire.text(reminder.start, timeZone: timeZone)
        priority = reminder.priority == .none ? nil : reminder.priority.rawValue
        flagged = reminder.isFlagged ? true : nil
        tags = reminder.tags.isEmpty ? nil : reminder.tags
        url = reminder.url?.absoluteString
        notes = reminder.notes.map { detail == .full ? $0 : Self.shortened($0) }
        alarms = reminder.alarms.isEmpty ? nil : reminder.alarms.map { AlarmOutput($0, timeZone: timeZone) }
        `repeat` = reminder.recurrence.map { RepeatOutput($0, timeZone: timeZone) }
        images = reminder.imageCount > 0 ? reminder.imageCount : nil
        if detail == .full {
            subtasks = reminder.subtaskIDs.flatMap { $0.isEmpty ? nil : $0 }
            created = Wire.text(reminder.creationDate, timeZone: timeZone)
            modified = Wire.text(reminder.modificationDate, timeZone: timeZone)
        }
    }

    private static func shortened(_ notes: String) -> String {
        notes.count <= summaryNotesLength ? notes : notes.prefix(summaryNotesLength) + "…"
    }
}

struct AlarmOutput: Encodable, Sendable {
    var at: String?
    var beforeDueMinutes: Int?

    init(_ alarm: ReminderAlarm, timeZone: TimeZone) {
        switch alarm {
        case .at(let date): at = Wire.text(date, timeZone: timeZone)
        case .beforeDue(let minutes): beforeDueMinutes = minutes
        }
    }
}

struct RepeatOutput: Encodable, Sendable {
    let frequency: String
    var interval: Int?
    var daysOfWeek: [String]?
    var daysOfMonth: [Int]?
    var until: String?
    var count: Int?

    init(_ rule: RecurrenceRule, timeZone: TimeZone) {
        frequency = rule.frequency.rawValue
        interval = rule.interval == 1 ? nil : rule.interval
        daysOfWeek = rule.daysOfWeek.isEmpty ? nil : rule.daysOfWeek.map(\.rawValue)
        daysOfMonth = rule.daysOfMonth.isEmpty ? nil : rule.daysOfMonth
        switch rule.end {
        case .until(let date): until = Wire.text(date, timeZone: timeZone)
        case .count(let total): count = total
        case nil: break
        }
    }
}

struct ListOutput: Encodable, Sendable {
    let id: String
    let name: String
    var color: String?
    let account: String
    var `default`: Bool?
    var readOnly: Bool?
    let open: Int
    var sections: [SectionOutput]?

    init(_ list: ReminderList) {
        id = list.id
        name = list.name
        color = list.color
        account = list.accountName
        `default` = list.isDefault ? true : nil
        readOnly = list.isReadOnly ? true : nil
        open = list.openCount
        sections = list.sections.isEmpty ? nil : list.sections.map(SectionOutput.init)
    }
}

struct SectionOutput: Encodable, Sendable {
    let id: String
    let name: String

    init(_ section: ReminderSection) {
        id = section.id
        name = section.name
    }
}

/// The result of create_reminders and update_reminders.
struct WriteOutput: Encodable, Sendable {
    let reminders: [ReminderOutput]
    var warnings: [String]?

    init(_ result: ReminderWriteResult, timeZone: TimeZone) {
        reminders = result.reminders.map { ReminderOutput($0, detail: .summary, timeZone: timeZone) }
        warnings = result.warnings.isEmpty ? nil : result.warnings
    }
}
