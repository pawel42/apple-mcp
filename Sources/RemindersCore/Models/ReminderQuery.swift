import AppleMCPKit

/// Which reminders to find and how to order them.
public struct ReminderQuery: Sendable, Equatable {
    public enum Status: String, Sendable, CaseIterable {
        case open, completed, all
    }

    /// Shortcuts that match the Reminders app's smart lists. Each implies open reminders.
    public enum View: String, Sendable, CaseIterable {
        /// Due today or overdue.
        case today
        /// Has a due date.
        case scheduled
        case flagged
        /// Past its due day or time.
        case overdue
    }

    public enum Sort: String, Sendable, CaseIterable {
        /// Soonest due first; reminders without a due date last.
        case due
        /// Highest priority first.
        case priority
        /// Newest first.
        case created
        /// Most recently completed first.
        case completed
        case title
    }

    public var view: View?
    /// List names or ids. Empty means every list.
    public var lists: [String]
    public var status: Status
    /// Matched against title and notes, ignoring case and accents.
    public var text: String?
    /// Matches reminders carrying any of these tags.
    public var tags: [String]
    public var isFlagged: Bool?
    public var priority: ReminderPriority?
    public var dueFrom: DateOrDateTime?
    public var dueTo: DateOrDateTime?
    public var completedFrom: DateOrDateTime?
    public var completedTo: DateOrDateTime?
    /// Only subtasks of this reminder.
    public var parentID: String?
    public var sort: Sort?
    public var limit: Int
    public var offset: Int

    public init(
        view: View? = nil,
        lists: [String] = [],
        status: Status = .open,
        text: String? = nil,
        tags: [String] = [],
        isFlagged: Bool? = nil,
        priority: ReminderPriority? = nil,
        dueFrom: DateOrDateTime? = nil,
        dueTo: DateOrDateTime? = nil,
        completedFrom: DateOrDateTime? = nil,
        completedTo: DateOrDateTime? = nil,
        parentID: String? = nil,
        sort: Sort? = nil,
        limit: Int = 50,
        offset: Int = 0
    ) {
        self.view = view
        self.lists = lists
        self.status = status
        self.text = text
        self.tags = tags
        self.isFlagged = isFlagged
        self.priority = priority
        self.dueFrom = dueFrom
        self.dueTo = dueTo
        self.completedFrom = completedFrom
        self.completedTo = completedTo
        self.parentID = parentID
        self.sort = sort
        self.limit = limit
        self.offset = offset
    }

    /// The status that applies once the view is taken into account.
    public var effectiveStatus: Status { view == nil ? status : .open }

    /// The order that applies when none was asked for.
    public var effectiveSort: Sort { sort ?? (effectiveStatus == .completed ? .completed : .due) }
}

/// One page of search results.
public struct ReminderPage: Sendable, Equatable {
    public let reminders: [Reminder]
    /// Matches across all pages.
    public let total: Int

    public init(reminders: [Reminder], total: Int) {
        self.reminders = reminders
        self.total = total
    }
}
