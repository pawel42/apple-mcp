import Foundation

/// What the planner knows about the current data.
struct WriteContext: Sendable {
    /// Every list, with sections when a write refers to one.
    var lists: [ReminderList]
    /// The reminders being changed, the parents named and the subtasks involved, with their extras.
    var reminders: [String: Reminder]
    /// Subtask ids of the reminders being changed.
    var subtaskIDs: [String: [String]] = [:]
    /// Whether ReminderKit can be used.
    var extrasAvailable: Bool
}

/// A reminder to create, split into its EventKit and ReminderKit parts.
struct PlannedCreate: Sendable {
    var draft: ReminderDraft
    var listID: String
    /// ReminderKit changes. The reminder id is filled in once EventKit has created the reminder.
    var extras: ExtrasChange
}

/// Updates split into one EventKit transaction and one ReminderKit save.
struct UpdatePlan: Sendable {
    /// Core changes, with the list to move each reminder to (`nil` to leave it).
    var eventKit: [(update: ReminderUpdate, listID: String?)] = []
    var extras: [ExtrasChange] = []
}

/// Checks drafts and updates against the current data and splits them into EventKit and ReminderKit work.
///
/// Everything it needs is in the context, so the rules are testable without touching Reminders.
struct WritePlanner {
    static let extrasFeature = "Flags, tags, subtasks, sections and images"

    let context: WriteContext
    var loadImage: (String) throws(RemindersError) -> ImageFile = ImageFile.load(path:)

    // MARK: - Create

    func planCreate(_ drafts: [ReminderDraft]) throws(RemindersError) -> [PlannedCreate] {
        try checkImageCount(drafts.reduce(0) { $0 + $1.imagePaths.count })
        var plans: [PlannedCreate] = []
        for draft in drafts {
            plans.append(try planCreate(draft))
        }
        return plans
    }

    private func planCreate(_ original: ReminderDraft) throws(RemindersError) -> PlannedCreate {
        var draft = original
        if draft.isFlagged || !draft.tags.isEmpty || draft.parentID != nil || draft.section != nil
            || !draft.imagePaths.isEmpty
        {
            try requireExtras()
        }
        draft.title = try Self.title(draft.title)
        let list = try listForNewReminder(draft)
        var extras = ExtrasChange(reminderID: "", listID: list.id)
        if draft.isFlagged { extras.isFlagged = true }
        let tags = try Self.cleanTags(draft.tags)
        if !tags.isEmpty { extras.tags = ExtrasChange.TagEdit(replacement: tags) }
        if let parentID = draft.parentID { extras.parentID = .set(parentID) }
        if let section = draft.section {
            extras.sectionID = .set(try list.sections.resolve(section, listName: list.name).id)
        }
        extras.images = try loadImages(draft.imagePaths)
        if let url = draft.url, context.extrasAvailable {
            // The Reminders app shows links stored as attachments, not EventKit's url field.
            extras.url = .set(url)
            draft.url = nil
        }
        return PlannedCreate(draft: draft, listID: list.id, extras: extras)
    }

    private func listForNewReminder(_ draft: ReminderDraft) throws(RemindersError) -> ReminderList {
        var parent: Reminder?
        if let parentID = draft.parentID {
            let found = try reminder(parentID)
            guard found.parentID == nil else { throw Self.nestedSubtask(found) }
            parent = found
        }
        let list: ReminderList
        if let reference = draft.list {
            list = try context.lists.resolve(reference)
            if let parent, parent.listID != list.id { throw Self.subtaskInOtherList(parent) }
        } else if let parent {
            list = try self.list(id: parent.listID)
        } else if let defaultList = context.lists.first(where: \.isDefault) {
            list = defaultList
        } else {
            throw .invalidInput("There is no default list. Give a list.")
        }
        guard !list.isReadOnly else { throw .listReadOnly(list.name) }
        return list
    }

    // MARK: - Update

    func planUpdate(_ updates: [ReminderUpdate]) throws(RemindersError) -> UpdatePlan {
        let ids = Set(updates.map(\.id))
        guard ids.count == updates.count else {
            throw .invalidInput("Each reminder can appear only once per call.")
        }
        try checkImageCount(updates.reduce(0) { $0 + $1.addImagePaths.count })
        var plan = UpdatePlan()
        var cascades: [String: (update: ReminderUpdate, listID: String?)] = [:]
        for update in updates {
            let planned = try planUpdate(update)
            let moved = planned.list.id != planned.current.listID
            if planned.core.changesCoreFields || moved {
                plan.eventKit.append((planned.core, moved ? planned.list.id : nil))
            }
            if !planned.extras.isEmpty { plan.extras.append(planned.extras) }

            // Subtasks follow their parent to another list, and are completed with it.
            for childID in context.subtaskIDs[update.id] ?? [] where !ids.contains(childID) {
                var cascade = cascades[childID] ?? (ReminderUpdate(id: childID), nil)
                if moved { cascade.listID = planned.list.id }
                if update.isCompleted == true, context.reminders[childID]?.isCompleted == false {
                    cascade.update.isCompleted = true
                }
                cascades[childID] = cascade
            }
        }
        plan.eventKit += cascades.values
            .filter { $0.listID != nil || $0.update.isCompleted != nil }
            .sorted { $0.update.id < $1.update.id }
        return plan
    }

    private struct PlannedUpdate {
        var core: ReminderUpdate
        var current: Reminder
        var list: ReminderList
        var extras: ExtrasChange
    }

    private func planUpdate(_ original: ReminderUpdate) throws(RemindersError) -> PlannedUpdate {
        var update = original
        let current = try reminder(update.id)
        if update.changesExtras { try requireExtras() }
        if let title = update.title { update.title = try Self.title(title) }
        if update.tags != nil, !update.addTags.isEmpty || !update.removeTags.isEmpty {
            throw .invalidInput("Give either tags (to replace them all) or add_tags/remove_tags, not both.")
        }

        var list = try self.list(id: current.listID)
        if let reference = update.list { list = try context.lists.resolve(reference) }
        var extras = ExtrasChange(reminderID: current.id, listID: list.id)

        switch update.parentID {
        case .set(let parentID):
            let parent = try reminder(parentID)
            guard parent.id != current.id else { throw .invalidInput("A reminder can't be its own subtask.") }
            guard parent.parentID == nil else { throw Self.nestedSubtask(parent) }
            guard (context.subtaskIDs[current.id] ?? []).isEmpty else {
                throw .invalidInput("'\(current.title)' has subtasks, so it can't become a subtask.")
            }
            if update.list == nil {
                list = try self.list(id: parent.listID)
            } else if list.id != parent.listID {
                throw Self.subtaskInOtherList(parent)
            }
            if current.parentID != parent.id { extras.parentID = .set(parent.id) }
        case .clear:
            if current.parentID != nil { extras.parentID = .clear }
        case .keep:
            // A subtask moved to another list on its own becomes a top-level reminder there.
            if current.parentID != nil, list.id != current.listID { extras.parentID = .clear }
        }
        guard !list.isReadOnly else { throw .listReadOnly(list.name) }
        extras.listID = list.id

        switch update.section {
        case .set(let reference): extras.sectionID = .set(try list.sections.resolve(reference, listName: list.name).id)
        case .clear: extras.sectionID = .clear
        case .keep: break
        }
        extras.isFlagged = update.isFlagged
        if let tags = update.tags {
            extras.tags = ExtrasChange.TagEdit(replacement: try Self.cleanTags(tags))
        } else if !update.addTags.isEmpty || !update.removeTags.isEmpty {
            extras.tags = ExtrasChange.TagEdit(
                add: try Self.cleanTags(update.addTags),
                remove: try Self.cleanTags(update.removeTags)
            )
        }
        extras.images = try loadImages(update.addImagePaths)
        if context.extrasAvailable {
            switch update.url {
            case .set(let url):
                extras.url = .set(url)
                update.url = .keep
            case .clear:
                // Clear both places a link can be stored.
                extras.url = .clear
            case .keep:
                break
            }
        }
        return PlannedUpdate(core: update, current: current, list: list, extras: extras)
    }

    // MARK: - Helpers

    private func reminder(_ id: String) throws(RemindersError) -> Reminder {
        guard let reminder = context.reminders[id] else { throw .reminderNotFound(id) }
        return reminder
    }

    private func list(id: String) throws(RemindersError) -> ReminderList {
        guard let list = context.lists.first(where: { $0.id == id }) else { throw .listNotFound(id) }
        return list
    }

    private func requireExtras() throws(RemindersError) {
        guard context.extrasAvailable else { throw .featureUnavailable(Self.extrasFeature) }
    }

    private func checkImageCount(_ count: Int) throws(RemindersError) {
        guard count <= ReminderLimits.imagesPerWrite else {
            throw .invalidInput("Attach at most \(ReminderLimits.imagesPerWrite) images per call.")
        }
    }

    private func loadImages(_ paths: [String]) throws(RemindersError) -> [ImageFile] {
        var images: [ImageFile] = []
        for path in paths {
            images.append(try loadImage(path))
        }
        return images
    }

    static func title(_ raw: String) throws(RemindersError) -> String {
        let title = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !title.isEmpty else { throw .invalidInput("Reminder titles can't be empty.") }
        return title
    }

    static func cleanTags(_ raw: [String]) throws(RemindersError) -> [String] {
        var tags: [String] = []
        for tag in raw {
            tags.append(try TagName.clean(tag))
        }
        return tags
    }

    private static func nestedSubtask(_ parent: Reminder) -> RemindersError {
        .invalidInput("'\(parent.title)' is a subtask itself, and subtasks can't have subtasks.")
    }

    private static func subtaskInOtherList(_ parent: Reminder) -> RemindersError {
        .invalidInput("A subtask must be in its parent's list ('\(parent.listName)'). Leave out list.")
    }
}

extension ReminderUpdate {
    /// Whether EventKit has anything to save.
    var changesCoreFields: Bool {
        title != nil || notes.newValue != nil || url.newValue != nil || due.newValue != nil || start.newValue != nil
            || priority != nil || isCompleted != nil || alarms != nil || recurrence.newValue != nil
    }

    /// Whether the update needs ReminderKit.
    var changesExtras: Bool {
        isFlagged != nil || tags != nil || !addTags.isEmpty || !removeTags.isEmpty || section.newValue != nil
            || parentID.newValue != nil || !addImagePaths.isEmpty
    }
}
