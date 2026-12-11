import Foundation

/// Finds an item by id, or by name ignoring case, as people and models refer to lists and sections.
enum NamedReference {
    enum Failure: Error, Equatable {
        case notFound
        case ambiguous([String])
    }

    static func resolve<Item>(
        _ reference: String,
        in items: [Item],
        id: (Item) -> String,
        name: (Item) -> String
    ) -> Result<Item, Failure> {
        if let match = items.first(where: { id($0) == reference }) {
            return .success(match)
        }
        let trimmed = reference.trimmingCharacters(in: .whitespaces)
        let matches = items.filter { name($0).compare(trimmed, options: [.caseInsensitive]) == .orderedSame }
        switch matches.count {
        case 0: return .failure(.notFound)
        case 1: return .success(matches[0])
        default: return .failure(.ambiguous(matches.map(id)))
        }
    }
}

extension [ReminderList] {
    /// The list named or identified by `reference`.
    func resolve(_ reference: String) throws(RemindersError) -> ReminderList {
        switch NamedReference.resolve(reference, in: self, id: \.id, name: \.name) {
        case .success(let list): return list
        case .failure(.notFound): throw .listNotFound(reference)
        case .failure(.ambiguous(let ids)): throw .ambiguousList(reference, matches: ids)
        }
    }
}

extension [ReminderSection] {
    /// The section named or identified by `reference` within `listName`.
    func resolve(_ reference: String, listName: String) throws(RemindersError) -> ReminderSection {
        switch NamedReference.resolve(reference, in: self, id: \.id, name: \.name) {
        case .success(let section): return section
        case .failure: throw .sectionNotFound(reference, list: listName)
        }
    }
}
