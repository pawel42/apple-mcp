import Foundation

/// The rules Reminders applies to tag names.
public enum TagName {
    /// The name as stored: without a leading `#` and surrounding spaces.
    /// Reminders tags are single words, so names containing whitespace are rejected.
    public static func clean(_ raw: String) throws(RemindersError) -> String {
        var name = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        while name.hasPrefix("#") { name.removeFirst() }
        guard !name.isEmpty else { throw .invalidInput("Tag names can't be empty.") }
        guard name.rangeOfCharacter(from: .whitespacesAndNewlines) == nil else {
            throw .invalidInput(
                "Tag '\(raw)' contains a space. Reminders tags are single words, such as '\(name.replacingOccurrences(of: " ", with: "-"))'."
            )
        }
        return name
    }

    /// The form used to compare tags, which Reminders treats case-insensitively.
    public static func key(_ name: String) -> String {
        var name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        while name.hasPrefix("#") { name.removeFirst() }
        return name.lowercased()
    }
}
