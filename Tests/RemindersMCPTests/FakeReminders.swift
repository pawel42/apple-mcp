import Foundation
import RemindersCore

/// An in-memory stand-in for the Reminders repositories that records what the tools asked for.
actor FakeReminders: ReminderRepository, ReminderListRepository {
    var stored: [Reminder] = []
    var storedLists: [ReminderList] = []
    private(set) var queries: [ReminderQuery] = []
    private(set) var drafts: [ReminderDraft] = []
    private(set) var updates: [ReminderUpdate] = []
    private(set) var listChanges: [ListChange] = []

    func store(_ reminders: [Reminder], lists: [ReminderList] = []) {
        stored = reminders
        storedLists = lists
    }

    func search(_ query: ReminderQuery) async throws -> ReminderPage {
        queries.append(query)
        let page = stored.dropFirst(query.offset).prefix(query.limit)
        return ReminderPage(reminders: Array(page), total: stored.count)
    }

    func reminders(ids: [String]) async throws -> [Reminder] {
        try ids.map { id in
            guard let reminder = stored.first(where: { $0.id == id }) else { throw RemindersError.reminderNotFound(id) }
            return reminder
        }
    }

    func create(_ drafts: [ReminderDraft]) async throws -> ReminderWriteResult {
        self.drafts += drafts
        let created = drafts.enumerated().map { index, draft in
            Reminder(id: "new-\(index)", title: draft.title, listID: "inbox", listName: "Inbox")
        }
        return ReminderWriteResult(reminders: created, warnings: ["partly done"])
    }

    func update(_ updates: [ReminderUpdate]) async throws -> ReminderWriteResult {
        self.updates += updates
        return ReminderWriteResult(reminders: try await reminders(ids: updates.map(\.id)))
    }

    func delete(ids: [String]) async throws -> Int { ids.count }

    func tags() async throws -> [TagUsage] { [TagUsage(name: "home", openCount: 3)] }

    func lists() async throws -> [ReminderList] { storedLists }

    func saveList(_ change: ListChange) async throws -> ReminderList {
        listChanges.append(change)
        return ReminderList(
            id: "new", name: change.name ?? "", accountName: "iCloud", isDefault: false, isReadOnly: false)
    }

    func deleteList(_ reference: String) async throws -> ReminderList {
        guard let list = storedLists.first(where: { $0.id == reference }) else {
            throw RemindersError.listNotFound(reference)
        }
        return list
    }

    func saveSection(list: String, id: String?, name: String) async throws -> ReminderSection {
        ReminderSection(id: id ?? "new", name: name)
    }

    func deleteSection(list: String, section: String) async throws -> ReminderSection {
        ReminderSection(id: section, name: "Old")
    }
}
