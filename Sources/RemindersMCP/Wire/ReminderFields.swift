import AppleMCPKit
import Foundation
import MCPCore
import RemindersCore

/// Schemas for the fields that several reminder tools share.
enum FieldSchemas {
    static let dateFormat = "YYYY-MM-DD for a day, or YYYY-MM-DDTHH:MM for a time (local time)"

    static func date(_ meaning: String) -> JSONValue {
        JSONSchema.string("\(meaning): \(dateFormat).")
    }

    static let priority = JSONSchema.string("Priority.", oneOf: ReminderPriority.allCases.map(\.rawValue))

    static let tags = JSONSchema.array(
        of: JSONSchema.string("A tag: one word, without '#'."),
        "Tags. Call list_tags first to reuse existing tags."
    )

    static let images = JSONSchema.array(
        of: JSONSchema.string("Absolute path of an image file (PNG, JPEG, HEIC…), up to 20 MB."),
        "Images to attach. They can't be read back or removed through this server.",
        maxItems: ReminderLimits.imagesPerWrite
    )

    static let alarms = JSONSchema.array(
        of: JSONSchema.object(
            [
                "at": JSONSchema.string("Notify at this time: YYYY-MM-DDTHH:MM (local time)."),
                "before_due_minutes": JSONSchema.integer(
                    "Notify this many minutes before the due time (0 = at the due time).", minimum: 0),
            ],
            description: "Give 'at' or 'before_due_minutes'."
        ),
        "Notifications. Without alarms, a reminder with a due time notifies at that time."
    )

    static let repeatRule = JSONSchema.object(
        [
            "frequency": JSONSchema.string("How often.", oneOf: RecurrenceRule.Frequency.allCases.map(\.rawValue)),
            "interval": JSONSchema.integer("Every this many days, weeks, months or years. Default 1.", minimum: 1),
            "days_of_week": JSONSchema.array(
                of: JSONSchema.string("A weekday.", oneOf: Weekday.allCases.map(\.rawValue)),
                "For weekly repeats: the days it falls on."
            ),
            "days_of_month": JSONSchema.array(
                of: JSONSchema.integer("A day of the month, or -1 for the last day.", minimum: -1, maximum: 31),
                "For monthly repeats: the days it falls on."
            ),
            "until": JSONSchema.string("Last day it repeats: YYYY-MM-DD."),
            "count": JSONSchema.integer("How many times it happens in all.", minimum: 1),
        ],
        required: ["frequency"],
        description: "Makes the reminder repeat. A repeating reminder needs a due date."
    )
}

struct AlarmInput: Decodable, Sendable {
    var at: String?
    var beforeDueMinutes: Int?

    func alarm(timeZone: TimeZone) throws(ToolError) -> ReminderAlarm {
        switch (at, beforeDueMinutes) {
        case (let at?, nil):
            let date = try Wire.date(at, "alarms.at", timeZone: timeZone)
            guard !date.isAllDay else {
                throw ToolError("'alarms.at' needs a time, such as 2026-05-01T09:00.")
            }
            return .at(date.startDate(in: timeZone))
        case (nil, let minutes?):
            guard minutes >= 0 else { throw ToolError("'alarms.before_due_minutes' can't be negative.") }
            return .beforeDue(minutes: minutes)
        default:
            throw ToolError("Each alarm needs either 'at' or 'before_due_minutes', not both.")
        }
    }

    static func alarms(_ inputs: [AlarmInput], timeZone: TimeZone) throws(ToolError) -> [ReminderAlarm] {
        var alarms: [ReminderAlarm] = []
        for input in inputs {
            alarms.append(try input.alarm(timeZone: timeZone))
        }
        return alarms
    }
}

struct RepeatInput: Decodable, Sendable {
    var frequency: String
    var interval: Int?
    var daysOfWeek: [String]?
    var daysOfMonth: [Int]?
    var until: String?
    var count: Int?

    func rule(timeZone: TimeZone) throws(ToolError) -> RecurrenceRule {
        guard let frequency: RecurrenceRule.Frequency = try Wire.choice(frequency, "repeat.frequency") else {
            throw ToolError("'repeat.frequency' is required.")
        }
        let interval = interval ?? 1
        guard interval >= 1 else { throw ToolError("'repeat.interval' must be 1 or more.") }

        var weekdays: [Weekday] = []
        for day in daysOfWeek ?? [] {
            if let weekday: Weekday = try Wire.choice(day, "repeat.days_of_week") { weekdays.append(weekday) }
        }
        guard weekdays.isEmpty || frequency == .weekly else {
            throw ToolError("'repeat.days_of_week' only works with weekly repeats.")
        }
        let monthDays = daysOfMonth ?? []
        guard monthDays.allSatisfy({ (1...31).contains($0) || $0 == -1 }) else {
            throw ToolError("'repeat.days_of_month' takes 1 to 31, or -1 for the last day.")
        }
        guard monthDays.isEmpty || frequency == .monthly else {
            throw ToolError("'repeat.days_of_month' only works with monthly repeats.")
        }

        let end: RecurrenceRule.End?
        switch (until, count) {
        case (nil, nil):
            end = nil
        case (let until?, nil):
            let date = try Wire.date(until, "repeat.until", timeZone: timeZone)
            end = .until(.day(of: date.startDate(in: timeZone), in: timeZone))
        case (nil, let count?):
            guard count >= 1 else { throw ToolError("'repeat.count' must be 1 or more.") }
            end = .count(count)
        default:
            throw ToolError("Give 'repeat.until' or 'repeat.count', not both.")
        }
        return RecurrenceRule(
            frequency: frequency,
            interval: interval,
            daysOfWeek: weekdays,
            daysOfMonth: monthDays,
            end: end
        )
    }
}
