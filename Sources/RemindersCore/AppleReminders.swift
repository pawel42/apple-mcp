import Foundation

/// The Reminders data on this Mac: the repositories, sharing one connection.
public struct AppleReminders: Sendable {
    public let reminders: SystemReminders
    public let lists: SystemReminderLists
    private let eventKit: EventKitStore

    public init(timeZone: TimeZone = .current) {
        let eventKit = EventKitStore(timeZone: timeZone)
        let backend = RemindersBackend(eventKit: eventKit, reminderKit: ReminderKitStore(), timeZone: timeZone)
        self.eventKit = eventKit
        reminders = SystemReminders(backend: backend)
        lists = SystemReminderLists(backend: backend)
    }

    /// Asks macOS for Reminders access if it hasn't been decided yet. Returns whether access is granted.
    public func requestAccess() async throws -> Bool {
        try await eventKit.requestAccess()
    }
}
