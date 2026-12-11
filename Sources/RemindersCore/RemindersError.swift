import Foundation

/// Why a Reminders operation failed, phrased so the user or model knows what to do next.
public enum RemindersError: LocalizedError, Equatable {
    case accessDenied
    case listNotFound(String)
    case ambiguousList(String, matches: [String])
    case listReadOnly(String)
    case sectionNotFound(String, list: String)
    case reminderNotFound(String)
    /// A feature that needs the Reminders app's private framework, which isn't usable on this Mac.
    case featureUnavailable(String)
    case invalidImage(path: String, reason: String)
    case invalidInput(String)
    case operationFailed(String)

    public var errorDescription: String? {
        switch self {
        case .accessDenied:
            "Reminders access is off. Turn on reminders-mcp in System Settings > Privacy & Security > "
                + "Reminders (or run `reminders-mcp authorize` in Terminal), then try again."
        case .listNotFound(let reference):
            "No list named or with id '\(reference)'. Call list_lists to see the lists."
        case .ambiguousList(let reference, let matches):
            "'\(reference)' matches several lists (\(matches.joined(separator: ", "))). Use the list id instead."
        case .listReadOnly(let name):
            "The list '\(name)' is read-only."
        case .sectionNotFound(let reference, let list):
            "The list '\(list)' has no section named or with id '\(reference)'."
        case .reminderNotFound(let id):
            "No reminder with id '\(id)'."
        case .featureUnavailable(let feature):
            "\(feature) isn't available: this macOS version doesn't expose it to reminders-mcp."
        case .invalidImage(let path, let reason):
            "Can't attach '\(path)': \(reason)."
        case .invalidInput(let message):
            message
        case .operationFailed(let message):
            message
        }
    }
}
