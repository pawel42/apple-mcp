import Foundation

/// Lists and sections on this Mac.
public struct SystemReminderLists: ReminderListRepository {
    private let backend: RemindersBackend

    init(backend: RemindersBackend) {
        self.backend = backend
    }

    public func lists() async throws -> [ReminderList] {
        try await backend.lists(openCounts: true, sections: true)
    }

    public func saveList(_ change: ListChange) async throws -> ReminderList {
        let name = try change.name.map(Self.name)
        let color = try change.color.map(ListColor.normalize)
        let id: String
        if let reference = change.id {
            let list = try await backend.lists().resolve(reference)
            guard name != nil || color != nil else {
                throw RemindersError.invalidInput("Give a new name or color for the list.")
            }
            try await backend.eventKit.updateList(id: list.id, name: name, colorHex: color)
            id = list.id
        } else {
            guard let name else { throw RemindersError.invalidInput("A new list needs a name.") }
            id = try await backend.eventKit.createList(name: name, colorHex: color).id
        }
        return try await details(ofList: id)
    }

    public func deleteList(_ reference: String) async throws -> ReminderList {
        let list = try await details(ofList: try await backend.lists().resolve(reference).id)
        try await backend.eventKit.deleteList(id: list.id)
        return list
    }

    public func saveSection(list reference: String, id: String?, name: String) async throws -> ReminderSection {
        let name = try Self.name(name)
        let list = try await editableListWithSections(reference)
        if let id {
            let section = try list.sections.resolve(id, listName: list.name)
            return try await backend.reminderKit.renameSection(listID: list.id, sectionID: section.id, name: name)
        }
        guard !list.sections.contains(where: { $0.name.caseInsensitiveCompare(name) == .orderedSame }) else {
            throw RemindersError.invalidInput("'\(list.name)' already has a section named '\(name)'.")
        }
        return try await backend.reminderKit.createSection(listID: list.id, name: name)
    }

    public func deleteSection(list reference: String, section: String) async throws -> ReminderSection {
        let list = try await editableListWithSections(reference)
        let section = try list.sections.resolve(section, listName: list.name)
        try await backend.reminderKit.deleteSection(listID: list.id, sectionID: section.id)
        return section
    }

    // MARK: - Helpers

    private func editableListWithSections(_ reference: String) async throws -> ReminderList {
        let lists = try await backend.lists(sections: true)
        guard await backend.reminderKit.isAvailable() else { throw RemindersError.featureUnavailable("Sections") }
        let list = try lists.resolve(reference)
        guard !list.isReadOnly else { throw RemindersError.listReadOnly(list.name) }
        return list
    }

    /// One list with its sections and open count.
    private func details(ofList id: String) async throws -> ReminderList {
        guard var list = try await backend.lists(sections: true).first(where: { $0.id == id }) else {
            throw RemindersError.listNotFound(id)
        }
        list.openCount = try await backend.eventKit.fetch(listIDs: [id], status: .open).count
        return list
    }

    private static func name(_ raw: String) throws(RemindersError) -> String {
        let name = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { throw .invalidInput("Names can't be empty.") }
        return name
    }
}
