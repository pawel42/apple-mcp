import AppleMCPKit
import Foundation

/// A reminder, with everything Reminders stores about it.
public struct Reminder: Sendable, Hashable, Identifiable {
    public let id: String
    public var title: String
    public var notes: String?
    public var listID: String
    public var listName: String
    public var isCompleted: Bool
    public var completionDate: Date?
    public var due: DateOrDateTime?
    public var start: DateOrDateTime?
    public var priority: ReminderPriority
    public var url: URL?
    public var alarms: [ReminderAlarm]
    public var recurrence: RecurrenceRule?
    public var creationDate: Date?
    public var modificationDate: Date?

    // Features only the Reminders app's own framework exposes. Defaults when it is unavailable.
    public var isFlagged: Bool
    public var tags: [String]
    public var parentID: String?
    public var section: ReminderSection?
    public var imageCount: Int
    /// Ids of this reminder's subtasks. Filled in for detailed lookups only.
    public var subtaskIDs: [String]?

    public init(
        id: String,
        title: String,
        notes: String? = nil,
        listID: String,
        listName: String,
        isCompleted: Bool = false,
        completionDate: Date? = nil,
        due: DateOrDateTime? = nil,
        start: DateOrDateTime? = nil,
        priority: ReminderPriority = .none,
        url: URL? = nil,
        alarms: [ReminderAlarm] = [],
        recurrence: RecurrenceRule? = nil,
        creationDate: Date? = nil,
        modificationDate: Date? = nil,
        isFlagged: Bool = false,
        tags: [String] = [],
        parentID: String? = nil,
        section: ReminderSection? = nil,
        imageCount: Int = 0,
        subtaskIDs: [String]? = nil
    ) {
        self.id = id
        self.title = title
        self.notes = notes
        self.listID = listID
        self.listName = listName
        self.isCompleted = isCompleted
        self.completionDate = completionDate
        self.due = due
        self.start = start
        self.priority = priority
        self.url = url
        self.alarms = alarms
        self.recurrence = recurrence
        self.creationDate = creationDate
        self.modificationDate = modificationDate
        self.isFlagged = isFlagged
        self.tags = tags
        self.parentID = parentID
        self.section = section
        self.imageCount = imageCount
        self.subtaskIDs = subtaskIDs
    }
}

/// How urgent a reminder is. EventKit stores 1–4 as high, 5 as medium and 6–9 as low.
public enum ReminderPriority: String, Sendable, CaseIterable, Comparable {
    case none, low, medium, high

    public init(eventKitValue: Int) {
        switch eventKitValue {
        case 1...4: self = .high
        case 5: self = .medium
        case 6...9: self = .low
        default: self = .none
        }
    }

    public var eventKitValue: Int {
        switch self {
        case .none: 0
        case .high: 1
        case .medium: 5
        case .low: 9
        }
    }

    public static func < (lhs: Self, rhs: Self) -> Bool {
        lhs.rank < rhs.rank
    }

    private var rank: Int {
        switch self {
        case .none: 0
        case .low: 1
        case .medium: 2
        case .high: 3
        }
    }
}

/// When a reminder notifies.
public enum ReminderAlarm: Sendable, Hashable {
    case at(Date)
    /// Minutes before the due time. Negative values notify after it.
    case beforeDue(minutes: Int)
}

/// How a reminder repeats.
public struct RecurrenceRule: Sendable, Hashable {
    public enum Frequency: String, Sendable, CaseIterable {
        case daily, weekly, monthly, yearly
    }

    public enum End: Sendable, Hashable {
        case until(DateOrDateTime)
        case count(Int)
    }

    public var frequency: Frequency
    public var interval: Int
    public var daysOfWeek: [Weekday]
    public var daysOfMonth: [Int]
    public var end: End?

    public init(
        frequency: Frequency,
        interval: Int = 1,
        daysOfWeek: [Weekday] = [],
        daysOfMonth: [Int] = [],
        end: End? = nil
    ) {
        self.frequency = frequency
        self.interval = interval
        self.daysOfWeek = daysOfWeek
        self.daysOfMonth = daysOfMonth
        self.end = end
    }
}

/// A day of the week, in Monday-first order.
public enum Weekday: String, Sendable, CaseIterable {
    case mon, tue, wed, thu, fri, sat, sun

    /// EventKit numbers days from Sunday = 1 to Saturday = 7.
    public init?(eventKitValue: Int) {
        guard let day = Self.allCases.first(where: { $0.eventKitValue == eventKitValue }) else { return nil }
        self = day
    }

    public var eventKitValue: Int {
        switch self {
        case .sun: 1
        case .mon: 2
        case .tue: 3
        case .wed: 4
        case .thu: 5
        case .fri: 6
        case .sat: 7
        }
    }
}
