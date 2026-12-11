import AppleMCPKit
import Foundation

/// Reminders on this Mac, read and changed through EventKit and ReminderKit.
public struct SystemReminders: ReminderRepository {
    private let backend: RemindersBackend

    init(backend: RemindersBackend) {
        self.backend = backend
    }

    // MARK: - Reading

    public func search(_ query: ReminderQuery) async throws -> ReminderPage {
        let timeZone = backend.timeZone
        let filter = ReminderFilter(query: query, now: Date(), timeZone: timeZone)
        var listIDs: [String]?
        if !query.lists.isEmpty {
            let lists = try await backend.lists()
            listIDs = try query.lists.map { try lists.resolve($0).id }
        }
        var matches = try await backend.eventKit.fetch(
            listIDs: listIDs,
            status: query.effectiveStatus,
            completedFrom: query.completedFrom?.startDate(in: timeZone),
            completedTo: query.completedTo?.endDate(in: timeZone)
        )
        .filter(filter.matchesBasics)
        if filter.needsExtras {
            guard await backend.reminderKit.isAvailable() else {
                throw RemindersError.featureUnavailable("Filtering by tags, flags or parent")
            }
            matches = try await backend.withExtras(matches).filter(filter.matchesExtras)
        }
        let page = await backend.enrich(filter.page(of: matches))
        return ReminderPage(reminders: page, total: matches.count)
    }

    public func reminders(ids: [String]) async throws -> [Reminder] {
        let found = try await backend.eventKit.reminders(ids: ids)
        let foundIDs = Set(found.map(\.id))
        if let missing = ids.first(where: { !foundIDs.contains($0) }) {
            throw RemindersError.reminderNotFound(missing)
        }
        return await backend.enrich(found, subtasks: true)
    }

    public func tags() async throws -> [TagUsage] {
        let open = try await backend.eventKit.fetch(listIDs: nil, status: .open)
        guard await backend.reminderKit.isAvailable() else { throw RemindersError.featureUnavailable("Tags") }
        var usage: [String: TagUsage] = [:]
        for tag in try await backend.withExtras(open).flatMap(\.tags) {
            let key = TagName.key(tag)
            usage[key] = TagUsage(name: usage[key]?.name ?? tag, openCount: (usage[key]?.openCount ?? 0) + 1)
        }
        return usage.values.sorted {
            $0.openCount != $1.openCount
                ? $0.openCount > $1.openCount
                : $0.name.localizedStandardCompare($1.name) == .orderedAscending
        }
    }

    // MARK: - Writing

    public func create(_ drafts: [ReminderDraft]) async throws -> ReminderWriteResult {
        guard !drafts.isEmpty else { return ReminderWriteResult(reminders: []) }
        let context = try await writeContext(
            reminderIDs: drafts.compactMap(\.parentID),
            subtasksOf: [],
            sections: drafts.contains { $0.section != nil }
        )
        let plans = try WritePlanner(context: context).planCreate(drafts)
        let ids = try await backend.eventKit.create(plans.map { ($0.draft, $0.listID) })
        let changes = zip(plans, ids).compactMap { plan, id -> ExtrasChange? in
            guard !plan.extras.isEmpty else { return nil }
            var change = plan.extras
            change.reminderID = id
            return change
        }
        let warnings = await applyExtras(changes, done: "Created")
        return ReminderWriteResult(reminders: try await reminders(ids: ids), warnings: warnings)
    }

    public func update(_ updates: [ReminderUpdate]) async throws -> ReminderWriteResult {
        guard !updates.isEmpty else { return ReminderWriteResult(reminders: []) }
        let ids = updates.map(\.id)
        let context = try await writeContext(
            reminderIDs: ids + updates.compactMap { $0.parentID.newValue ?? nil },
            subtasksOf: ids,
            sections: updates.contains { if case .set = $0.section { true } else { false } }
        )
        let plan = try WritePlanner(context: context).planUpdate(updates)
        if !plan.eventKit.isEmpty { try await backend.eventKit.update(plan.eventKit) }
        let warnings = await applyExtras(plan.extras, done: "Saved")
        return ReminderWriteResult(reminders: try await reminders(ids: ids), warnings: warnings)
    }

    public func delete(ids: [String]) async throws -> Int {
        try await backend.eventKit.delete(ids: Array(Set(ids)))
    }

    // MARK: - Helpers

    /// What the write planner needs to check a write: lists, the reminders involved and subtasks.
    private func writeContext(
        reminderIDs: [String], subtasksOf parentIDs: [String], sections: Bool
    )
        async throws -> WriteContext
    {
        let lists = try await backend.lists(sections: sections)
        let extrasAvailable = await backend.reminderKit.isAvailable()
        var subtaskIDs: [String: [String]] = [:]
        if extrasAvailable, !parentIDs.isEmpty {
            subtaskIDs = try await backend.reminderKit.subtaskIDs(parentIDs: parentIDs)
        }
        var reminders = try await backend.eventKit.reminders(ids: Array(Set(reminderIDs + subtaskIDs.values.joined())))
        if extrasAvailable { reminders = try await backend.withExtras(reminders) }
        return WriteContext(
            lists: lists,
            reminders: Dictionary(reminders.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first }),
            subtaskIDs: subtaskIDs,
            extrasAvailable: extrasAvailable
        )
    }

    /// Saves the ReminderKit part of a write. EventKit has already saved, so a failure here becomes a warning.
    private func applyExtras(_ changes: [ExtrasChange], done: String) async -> [String] {
        guard !changes.isEmpty else { return [] }
        do {
            try await backend.reminderKit.apply(changes)
            return []
        } catch {
            return [
                "\(done) the reminders, but their flags, tags, subtasks, sections, links or images "
                    + "weren't saved: \(StandardError.describe(error))"
            ]
        }
    }
}
