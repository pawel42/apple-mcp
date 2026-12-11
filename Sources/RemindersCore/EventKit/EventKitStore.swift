import AppleMCPKit
import EventKit

/// Lists and the core fields of reminders, through Apple's public EventKit framework.
///
/// The actor runs on its own serial queue because EventKit's save and lookup calls block.
/// The event store is created on first use, after access has been granted.
actor EventKitStore {
    private let queue = DispatchSerialQueue(label: "reminders-mcp.eventkit", autoreleaseFrequency: .workItem)
    private let timeZone: TimeZone
    private var store: EKEventStore?

    nonisolated var unownedExecutor: UnownedSerialExecutor { queue.asUnownedSerialExecutor() }

    init(timeZone: TimeZone = .current) {
        self.timeZone = timeZone
    }

    // MARK: - Access

    /// Asks for full Reminders access if it hasn't been decided yet. Returns whether it is granted.
    func requestAccess() async throws -> Bool {
        switch EKEventStore.authorizationStatus(for: .reminder) {
        case .fullAccess:
            return true
        case .notDetermined:
            return try await EKEventStore().requestFullAccessToReminders()
        default:
            return false
        }
    }

    private func eventStore() async throws -> EKEventStore {
        if let store { return store }
        guard try await requestAccess() else { throw RemindersError.accessDenied }
        // A store made after the grant sees all data; one made before it may not.
        let store = EKEventStore()
        self.store = store
        return store
    }

    // MARK: - Lists

    func lists() async throws -> [ReminderList] {
        let store = try await eventStore()
        let defaultID = store.defaultCalendarForNewReminders()?.calendarIdentifier
        return store.calendars(for: .reminder)
            .map { ReminderList($0, defaultListID: defaultID) }
            .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    /// Open reminders per list id.
    func openCounts() async throws -> [String: Int] {
        let store = try await eventStore()
        let predicate = store.predicateForIncompleteReminders(withDueDateStarting: nil, ending: nil, calendars: nil)
        let listIDs: [String] = await withCheckedContinuation { continuation in
            _ = store.fetchReminders(matching: predicate) { reminders in
                continuation.resume(returning: (reminders ?? []).compactMap { $0.calendar?.calendarIdentifier })
            }
        }
        return listIDs.reduce(into: [:]) { counts, id in counts[id, default: 0] += 1 }
    }

    func createList(name: String, colorHex: String?) async throws -> ReminderList {
        let store = try await eventStore()
        let calendar = EKCalendar(for: .reminder, eventStore: store)
        calendar.title = name
        if let color = colorHex.flatMap(ListColor.cgColor) { calendar.cgColor = color }
        guard let source = store.defaultCalendarForNewReminders()?.source else {
            throw RemindersError.operationFailed("There is no account to create the list in.")
        }
        calendar.source = source
        try store.saveCalendar(calendar, commit: true)
        return ReminderList(calendar, defaultListID: nil)
    }

    func updateList(id: String, name: String?, colorHex: String?) async throws {
        let calendar = try await writableCalendar(id)
        if let name { calendar.title = name }
        if let color = colorHex.flatMap(ListColor.cgColor) { calendar.cgColor = color }
        try await eventStore().saveCalendar(calendar, commit: true)
    }

    func deleteList(id: String) async throws {
        let calendar = try await writableCalendar(id)
        try await eventStore().removeCalendar(calendar, commit: true)
    }

    private func writableCalendar(_ id: String) async throws -> EKCalendar {
        guard let calendar = try await eventStore().calendar(withIdentifier: id) else {
            throw RemindersError.listNotFound(id)
        }
        guard calendar.allowsContentModifications else { throw RemindersError.listReadOnly(calendar.title) }
        return calendar
    }

    // MARK: - Reading reminders

    /// Reminders in the given lists (all lists when `nil`) with the given completion state.
    func fetch(
        listIDs: [String]?,
        status: ReminderQuery.Status,
        completedFrom: Date? = nil,
        completedTo: Date? = nil
    ) async throws -> [Reminder] {
        let store = try await eventStore()
        let calendars = listIDs.map { ids in ids.compactMap { store.calendar(withIdentifier: $0) } }
        let predicate =
            switch status {
            case .open:
                store.predicateForIncompleteReminders(withDueDateStarting: nil, ending: nil, calendars: calendars)
            case .completed:
                store.predicateForCompletedReminders(
                    withCompletionDateStarting: completedFrom,
                    ending: completedTo,
                    calendars: calendars
                )
            case .all:
                store.predicateForReminders(in: calendars)
            }
        let timeZone = timeZone
        return await withCheckedContinuation { continuation in
            _ = store.fetchReminders(matching: predicate) { reminders in
                continuation.resume(returning: (reminders ?? []).map { Reminder($0, timeZone: timeZone) })
            }
        }
    }

    /// The reminders with these ids, in that order. Unknown ids are skipped.
    func reminders(ids: [String]) async throws -> [Reminder] {
        let store = try await eventStore()
        return ids.compactMap { id in
            (store.calendarItem(withIdentifier: id) as? EKReminder).map { Reminder($0, timeZone: timeZone) }
        }
    }

    // MARK: - Writing reminders

    /// Creates the reminders in one transaction and returns their ids.
    func create(_ items: [(draft: ReminderDraft, listID: String)]) async throws -> [String] {
        let store = try await eventStore()
        var created: [EKReminder] = []
        do {
            for (draft, listID) in items {
                let reminder = EKReminder(eventStore: store)
                reminder.calendar = try await writableCalendar(listID)
                reminder.title = draft.title
                reminder.notes = draft.notes
                reminder.url = draft.url
                reminder.dueDateComponents = draft.due?.dateComponents(in: timeZone)
                reminder.startDateComponents = draft.start?.dateComponents(in: timeZone)
                reminder.priority = draft.priority.eventKitValue
                reminder.alarms = draft.alarms.isEmpty ? nil : draft.alarms.map(\.eventKitAlarm)
                reminder.recurrenceRules = draft.recurrence.map { [$0.eventKitRule(timeZone: timeZone)] }
                try store.save(reminder, commit: false)
                created.append(reminder)
            }
            try store.commit()
        } catch {
            store.reset()
            throw error
        }
        return created.map(\.calendarItemIdentifier)
    }

    /// Applies the core-field changes in one transaction. `listID` moves a reminder to that list.
    func update(_ items: [(update: ReminderUpdate, listID: String?)]) async throws {
        let store = try await eventStore()
        do {
            for (update, listID) in items {
                guard let reminder = store.calendarItem(withIdentifier: update.id) as? EKReminder else {
                    throw RemindersError.reminderNotFound(update.id)
                }
                guard reminder.calendar?.allowsContentModifications ?? false else {
                    throw RemindersError.listReadOnly(reminder.calendar?.title ?? "")
                }
                apply(update, to: reminder)
                if let listID, listID != reminder.calendar?.calendarIdentifier {
                    reminder.calendar = try await writableCalendar(listID)
                }
                try store.save(reminder, commit: false)
            }
            try store.commit()
        } catch {
            store.reset()
            throw error
        }
    }

    /// Deletes reminders in one transaction; their subtasks go with them. Returns how many existed.
    func delete(ids: [String]) async throws -> Int {
        let store = try await eventStore()
        var deleted = 0
        do {
            for id in ids {
                guard let reminder = store.calendarItem(withIdentifier: id) as? EKReminder else { continue }
                try store.remove(reminder, commit: false)
                deleted += 1
            }
            try store.commit()
        } catch {
            store.reset()
            throw error
        }
        return deleted
    }

    private func apply(_ update: ReminderUpdate, to reminder: EKReminder) {
        if let title = update.title { reminder.title = title }
        if let notes = update.notes.newValue { reminder.notes = notes }
        if let url = update.url.newValue { reminder.url = url }
        if let due = update.due.newValue { reminder.dueDateComponents = due?.dateComponents(in: timeZone) }
        if let start = update.start.newValue { reminder.startDateComponents = start?.dateComponents(in: timeZone) }
        if let priority = update.priority { reminder.priority = priority.eventKitValue }
        if let isCompleted = update.isCompleted { reminder.isCompleted = isCompleted }
        if let alarms = update.alarms {
            // Location alarms aren't modelled here, so keep them rather than silently dropping them.
            let locationAlarms = (reminder.alarms ?? []).filter { $0.structuredLocation != nil }
            let all = locationAlarms + alarms.map(\.eventKitAlarm)
            reminder.alarms = all.isEmpty ? nil : all
        }
        if let recurrence = update.recurrence.newValue {
            reminder.recurrenceRules = recurrence.map { [$0.eventKitRule(timeZone: timeZone)] }
        }
    }
}
