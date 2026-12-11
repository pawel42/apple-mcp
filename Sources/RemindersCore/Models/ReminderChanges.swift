import AppleMCPKit
import Foundation

/// Limits on what one write may carry.
public enum ReminderLimits {
    /// Images attached across all reminders in one call; they are held in memory until saved.
    public static let imagesPerWrite = 10
    public static let imageBytes = 20 * 1024 * 1024
}

/// A change to one optional field: leave it, set it, or clear it.
public enum FieldUpdate<Value: Sendable>: Sendable {
    case keep
    case set(Value)
    case clear

    /// The new value, `.some(nil)` when cleared, or `nil` when the field stays as it is.
    public var newValue: Value?? {
        switch self {
        case .keep: nil
        case .set(let value): .some(value)
        case .clear: .some(nil)
        }
    }
}

extension FieldUpdate: Equatable where Value: Equatable {}

/// A reminder to create.
public struct ReminderDraft: Sendable, Equatable {
    public var title: String
    /// List name or id. The default list when `nil`, or the parent's list for a subtask.
    public var list: String?
    public var notes: String?
    public var url: URL?
    public var due: DateOrDateTime?
    public var start: DateOrDateTime?
    public var priority: ReminderPriority
    public var alarms: [ReminderAlarm]
    public var recurrence: RecurrenceRule?
    public var isFlagged: Bool
    public var tags: [String]
    /// Makes the new reminder a subtask of this one.
    public var parentID: String?
    /// Section name or id within the reminder's list.
    public var section: String?
    /// Absolute paths of image files to attach.
    public var imagePaths: [String]

    public init(
        title: String,
        list: String? = nil,
        notes: String? = nil,
        url: URL? = nil,
        due: DateOrDateTime? = nil,
        start: DateOrDateTime? = nil,
        priority: ReminderPriority = .none,
        alarms: [ReminderAlarm] = [],
        recurrence: RecurrenceRule? = nil,
        isFlagged: Bool = false,
        tags: [String] = [],
        parentID: String? = nil,
        section: String? = nil,
        imagePaths: [String] = []
    ) {
        self.title = title
        self.list = list
        self.notes = notes
        self.url = url
        self.due = due
        self.start = start
        self.priority = priority
        self.alarms = alarms
        self.recurrence = recurrence
        self.isFlagged = isFlagged
        self.tags = tags
        self.parentID = parentID
        self.section = section
        self.imagePaths = imagePaths
    }
}

/// Changes to an existing reminder. Fields left at their defaults stay as they are.
public struct ReminderUpdate: Sendable, Equatable {
    public let id: String
    public var title: String?
    public var notes: FieldUpdate<String> = .keep
    public var url: FieldUpdate<URL> = .keep
    public var due: FieldUpdate<DateOrDateTime> = .keep
    public var start: FieldUpdate<DateOrDateTime> = .keep
    public var priority: ReminderPriority?
    /// Completing a reminder also completes its subtasks.
    public var isCompleted: Bool?
    /// Replaces all alarms.
    public var alarms: [ReminderAlarm]?
    public var recurrence: FieldUpdate<RecurrenceRule> = .keep
    public var isFlagged: Bool?
    /// Replaces all tags.
    public var tags: [String]?
    public var addTags: [String] = []
    public var removeTags: [String] = []
    /// Moves the reminder to this list (name or id).
    public var list: String?
    /// Section name or id; `.clear` takes the reminder out of its section.
    public var section: FieldUpdate<String> = .keep
    /// Parent reminder id; `.clear` makes a subtask a top-level reminder again.
    public var parentID: FieldUpdate<String> = .keep
    /// Absolute paths of image files to attach.
    public var addImagePaths: [String] = []

    public init(id: String) {
        self.id = id
    }
}

/// A list to create (no id) or change (with id).
public struct ListChange: Sendable, Equatable {
    public var id: String?
    public var name: String?
    /// `#RRGGBB` or a color name such as `blue`.
    public var color: String?

    public init(id: String? = nil, name: String? = nil, color: String? = nil) {
        self.id = id
        self.name = name
        self.color = color
    }
}

/// The reminders a write produced, plus anything that only partly worked.
public struct ReminderWriteResult: Sendable, Equatable {
    public let reminders: [Reminder]
    public let warnings: [String]

    public init(reminders: [Reminder], warnings: [String] = []) {
        self.reminders = reminders
        self.warnings = warnings
    }
}
