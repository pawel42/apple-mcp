/// A list of reminders, such as "Groceries".
public struct ReminderList: Sendable, Hashable, Identifiable {
    public let id: String
    public var name: String
    /// `#RRGGBB` in sRGB.
    public var color: String?
    public var accountName: String
    public var isDefault: Bool
    public var isReadOnly: Bool
    /// Number of reminders not yet completed.
    public var openCount: Int
    public var sections: [ReminderSection]

    public init(
        id: String,
        name: String,
        color: String? = nil,
        accountName: String,
        isDefault: Bool = false,
        isReadOnly: Bool = false,
        openCount: Int = 0,
        sections: [ReminderSection] = []
    ) {
        self.id = id
        self.name = name
        self.color = color
        self.accountName = accountName
        self.isDefault = isDefault
        self.isReadOnly = isReadOnly
        self.openCount = openCount
        self.sections = sections
    }
}

/// A heading inside a list that groups some of its reminders.
public struct ReminderSection: Sendable, Hashable, Identifiable {
    public let id: String
    public var name: String

    public init(id: String, name: String) {
        self.id = id
        self.name = name
    }
}

/// A tag and how many open reminders carry it.
public struct TagUsage: Sendable, Hashable {
    public let name: String
    public let openCount: Int

    public init(name: String, openCount: Int) {
        self.name = name
        self.openCount = openCount
    }
}
