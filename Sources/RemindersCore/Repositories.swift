/// Reads and changes lists and their sections.
public protocol ReminderListRepository: Sendable {
    /// Every list, with its sections and open-reminder count.
    func lists() async throws -> [ReminderList]

    /// Creates a list when `change.id` is `nil`, otherwise renames or recolors that list.
    func saveList(_ change: ListChange) async throws -> ReminderList

    /// Deletes a list and every reminder in it. Returns the list as it was.
    func deleteList(_ reference: String) async throws -> ReminderList

    /// Creates a section in `list` when `id` is `nil`, otherwise renames that section.
    func saveSection(list: String, id: String?, name: String) async throws -> ReminderSection

    /// Deletes a section. Its reminders stay in the list.
    func deleteSection(list: String, section: String) async throws -> ReminderSection
}

/// Finds, reads and changes reminders.
public protocol ReminderRepository: Sendable {
    func search(_ query: ReminderQuery) async throws -> ReminderPage

    /// Full details for these reminders, including subtask ids, in the order asked.
    func reminders(ids: [String]) async throws -> [Reminder]

    func create(_ drafts: [ReminderDraft]) async throws -> ReminderWriteResult

    func update(_ updates: [ReminderUpdate]) async throws -> ReminderWriteResult

    /// Deletes reminders and their subtasks. Returns how many of the given reminders were deleted.
    func delete(ids: [String]) async throws -> Int

    /// Tags on open reminders, most used first.
    func tags() async throws -> [TagUsage]
}
