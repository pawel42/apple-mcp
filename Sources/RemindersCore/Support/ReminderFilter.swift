import AppleMCPKit
import Foundation

/// The in-memory half of a search: which fetched reminders match a query, and in what order.
///
/// EventKit fetches by list and completion state only; everything else is decided here, so the
/// rules are exact (all-day versus timed due dates, inclusive ranges) and testable without data.
struct ReminderFilter {
    let query: ReminderQuery
    let now: Date
    let timeZone: TimeZone

    init(query: ReminderQuery, now: Date = Date(), timeZone: TimeZone = .current) {
        self.query = query
        self.now = now
        self.timeZone = timeZone
    }

    /// Whether matching needs tags, flags or parents, which come from a second lookup.
    var needsExtras: Bool {
        !query.tags.isEmpty || query.isFlagged != nil || query.parentID != nil || query.view == .flagged
    }

    /// Checks everything that EventKit data alone can decide.
    func matchesBasics(_ reminder: Reminder) -> Bool {
        switch query.effectiveStatus {
        case .open where reminder.isCompleted, .completed where !reminder.isCompleted:
            return false
        default:
            break
        }
        if let view = query.view, !matches(view, reminder) { return false }
        if let priority = query.priority, reminder.priority != priority { return false }
        if query.dueFrom != nil || query.dueTo != nil {
            guard let due = reminder.due, isWithin(due.startDate(in: timeZone), from: query.dueFrom, to: query.dueTo)
            else { return false }
        }
        if query.completedFrom != nil || query.completedTo != nil {
            guard let completed = reminder.completionDate,
                isWithin(completed, from: query.completedFrom, to: query.completedTo)
            else { return false }
        }
        if let text = query.text?.trimmingCharacters(in: .whitespaces), !text.isEmpty {
            guard
                reminder.title.localizedStandardContains(text)
                    || reminder.notes?.localizedStandardContains(text) == true
            else { return false }
        }
        return true
    }

    /// Checks tags, flags and parents. Call only on reminders whose extras are filled in.
    func matchesExtras(_ reminder: Reminder) -> Bool {
        if query.view == .flagged, !reminder.isFlagged { return false }
        if let flagged = query.isFlagged, reminder.isFlagged != flagged { return false }
        if let parentID = query.parentID, reminder.parentID != parentID { return false }
        if !query.tags.isEmpty {
            let wanted = Set(query.tags.map(TagName.key))
            guard reminder.tags.contains(where: { wanted.contains(TagName.key($0)) }) else { return false }
        }
        return true
    }

    /// The requested page of `reminders`, in the query's order.
    func page(of reminders: [Reminder]) -> [Reminder] {
        Array(sorted(reminders).dropFirst(max(query.offset, 0)).prefix(max(query.limit, 0)))
    }

    func sorted(_ reminders: [Reminder]) -> [Reminder] {
        reminders.sorted(by: areInIncreasingOrder)
    }

    // MARK: - Rules

    private func matches(_ view: ReminderQuery.View, _ reminder: Reminder) -> Bool {
        switch view {
        case .today:
            guard let due = reminder.due else { return false }
            return due.startDate(in: timeZone) < startOfTomorrow
        case .scheduled:
            return reminder.due != nil
        case .flagged:
            return true  // Decided by `matchesExtras`.
        case .overdue:
            guard let due = reminder.due else { return false }
            return due.isAllDay ? due.endDate(in: timeZone) <= startOfToday : due.startDate(in: timeZone) < now
        }
    }

    /// `from` is inclusive; `to` includes its whole day, or its exact minute for a time.
    private func isWithin(_ instant: Date, from: DateOrDateTime?, to: DateOrDateTime?) -> Bool {
        if let from, instant < from.startDate(in: timeZone) { return false }
        if let to, instant >= to.endDate(in: timeZone) { return false }
        return true
    }

    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        return calendar
    }

    private var startOfToday: Date { calendar.startOfDay(for: now) }

    private var startOfTomorrow: Date {
        calendar.date(byAdding: .day, value: 1, to: startOfToday) ?? .distantFuture
    }

    // MARK: - Order

    private func areInIncreasingOrder(_ lhs: Reminder, _ rhs: Reminder) -> Bool {
        let comparisons: [ComparisonResult]
        switch query.effectiveSort {
        case .due:
            comparisons = [dueOrder(lhs, rhs), priorityOrder(lhs, rhs), titleOrder(lhs, rhs)]
        case .priority:
            comparisons = [priorityOrder(lhs, rhs), dueOrder(lhs, rhs), titleOrder(lhs, rhs)]
        case .created:
            comparisons = [Self.descending(lhs.creationDate, rhs.creationDate), titleOrder(lhs, rhs)]
        case .completed:
            comparisons = [Self.descending(lhs.completionDate, rhs.completionDate), titleOrder(lhs, rhs)]
        case .title:
            comparisons = [titleOrder(lhs, rhs), dueOrder(lhs, rhs)]
        }
        return (comparisons.first { $0 != .orderedSame } ?? lhs.id.compare(rhs.id)) == .orderedAscending
    }

    private func dueOrder(_ lhs: Reminder, _ rhs: Reminder) -> ComparisonResult {
        Self.ascending(lhs.due?.startDate(in: timeZone), rhs.due?.startDate(in: timeZone))
    }

    private func priorityOrder(_ lhs: Reminder, _ rhs: Reminder) -> ComparisonResult {
        lhs.priority == rhs.priority
            ? .orderedSame : (lhs.priority > rhs.priority ? .orderedAscending : .orderedDescending)
    }

    private func titleOrder(_ lhs: Reminder, _ rhs: Reminder) -> ComparisonResult {
        lhs.title.localizedStandardCompare(rhs.title)
    }

    /// Earliest first; missing values last.
    private static func ascending(_ lhs: Date?, _ rhs: Date?) -> ComparisonResult {
        switch (lhs, rhs) {
        case (nil, nil): .orderedSame
        case (nil, _): .orderedDescending
        case (_, nil): .orderedAscending
        case (let lhs?, let rhs?): lhs.compare(rhs)
        }
    }

    /// Latest first; missing values last.
    private static func descending(_ lhs: Date?, _ rhs: Date?) -> ComparisonResult {
        switch (lhs, rhs) {
        case (nil, nil): .orderedSame
        case (nil, _): .orderedDescending
        case (_, nil): .orderedAscending
        case (let lhs?, let rhs?): rhs.compare(lhs)
        }
    }
}
