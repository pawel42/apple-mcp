import AppleMCPKit
import Foundation

/// The two stores behind the repositories, and the reads both repositories need.
///
/// EventKit is always asked first: it is what requests Reminders access, which ReminderKit needs too.
struct RemindersBackend: Sendable {
    let eventKit: EventKitStore
    let reminderKit: ReminderKitStore
    let timeZone: TimeZone

    /// Every list, with open-reminder counts and sections when asked (each costs a lookup).
    func lists(openCounts: Bool = false, sections: Bool = false) async throws -> [ReminderList] {
        var lists = try await eventKit.lists()
        if openCounts {
            let counts = try await eventKit.openCounts()
            for index in lists.indices {
                lists[index].openCount = counts[lists[index].id] ?? 0
            }
        }
        if sections, await reminderKit.isAvailable() {
            let all = try await reminderKit.sections(listIDs: lists.map(\.id))
            for index in lists.indices {
                lists[index].sections = all[lists[index].id] ?? []
            }
        }
        return lists
    }

    /// The reminders with tags, flags, parents, sections and links filled in, plus subtask ids when asked.
    ///
    /// Reading these is best effort: if ReminderKit fails, the EventKit data is still returned.
    func enrich(_ reminders: [Reminder], subtasks: Bool = false) async -> [Reminder] {
        guard !reminders.isEmpty, await reminderKit.isAvailable() else { return reminders }
        do {
            let ids = reminders.map(\.id)
            // Sections are looked up one reminder at a time, so only in lists that have sections.
            let sections = try await reminderKit.sections(listIDs: Array(Set(reminders.map(\.listID))))
            let lookups = Set(reminders.filter { !(sections[$0.listID] ?? []).isEmpty }.map(\.id))
            let extras = try await reminderKit.extras(for: ids, sectionLookups: lookups)
            var children: [String: [String]] = [:]
            if subtasks { children = try await reminderKit.subtaskIDs(parentIDs: ids) }
            return reminders.map { reminder in
                var reminder = extras[reminder.id].map(reminder.with) ?? reminder
                if subtasks { reminder.subtaskIDs = children[reminder.id] ?? [] }
                return reminder
            }
        } catch {
            StandardError.write("Couldn't read tags, flags, subtasks or sections: \(StandardError.describe(error))")
            return reminders
        }
    }

    /// The reminders with their extras but no sections: what filtering and write checks need.
    func withExtras(_ reminders: [Reminder]) async throws -> [Reminder] {
        guard !reminders.isEmpty else { return reminders }
        let extras = try await reminderKit.extras(for: reminders.map(\.id))
        return reminders.map { reminder in extras[reminder.id].map(reminder.with) ?? reminder }
    }
}
