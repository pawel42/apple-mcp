import Foundation

/// The parts of a reminder only ReminderKit knows about.
struct ReminderExtras: Sendable, Equatable {
    var isFlagged = false
    var tags: [String] = []
    var parentID: String?
    var section: ReminderSection?
    var imageCount = 0
    /// The link the Reminders app shows, stored as an attachment.
    var url: URL?
}

/// Changes to the parts of one reminder only ReminderKit can write.
struct ExtrasChange: Sendable {
    struct TagEdit: Sendable {
        var replacement: [String]?
        var add: [String] = []
        var remove: [String] = []
    }

    var reminderID: String
    /// The list the reminder is in once the change is done.
    var listID: String
    var isFlagged: Bool?
    var tags: TagEdit?
    var parentID: FieldUpdate<String> = .keep
    var sectionID: FieldUpdate<String> = .keep
    var url: FieldUpdate<URL> = .keep
    var images: [ImageFile] = []

    init(reminderID: String, listID: String) {
        self.reminderID = reminderID
        self.listID = listID
    }

    var isEmpty: Bool {
        isFlagged == nil && tags == nil && parentID.newValue == nil && sectionID.newValue == nil
            && url.newValue == nil && images.isEmpty
    }
}

extension Reminder {
    func with(_ extras: ReminderExtras) -> Reminder {
        var reminder = self
        reminder.isFlagged = extras.isFlagged
        reminder.tags = extras.tags
        reminder.parentID = extras.parentID
        reminder.section = extras.section
        reminder.imageCount = extras.imageCount
        reminder.url = extras.url ?? url
        return reminder
    }
}
