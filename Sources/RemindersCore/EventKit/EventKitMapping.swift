import AppleMCPKit
import EventKit

// Conversions between EventKit objects and the domain models.

extension Reminder {
    init(_ reminder: EKReminder, timeZone: TimeZone) {
        self.init(
            id: reminder.calendarItemIdentifier,
            title: reminder.title ?? "",
            notes: reminder.notes.flatMap { $0.isEmpty ? nil : $0 },
            listID: reminder.calendar?.calendarIdentifier ?? "",
            listName: reminder.calendar?.title ?? "",
            isCompleted: reminder.isCompleted,
            completionDate: reminder.completionDate,
            due: reminder.dueDateComponents.flatMap { DateOrDateTime($0, timeZone: timeZone) },
            start: reminder.startDateComponents.flatMap { DateOrDateTime($0, timeZone: timeZone) },
            priority: ReminderPriority(eventKitValue: reminder.priority),
            url: reminder.url,
            alarms: (reminder.alarms ?? []).compactMap(ReminderAlarm.init),
            recurrence: reminder.recurrenceRules?.first.flatMap { RecurrenceRule($0, timeZone: timeZone) },
            creationDate: reminder.creationDate,
            modificationDate: reminder.lastModifiedDate
        )
    }
}

extension ReminderList {
    init(_ calendar: EKCalendar, defaultListID: String?) {
        self.init(
            id: calendar.calendarIdentifier,
            name: calendar.title,
            color: ListColor.hex(of: calendar.cgColor),
            accountName: calendar.source?.title ?? "",
            isDefault: calendar.calendarIdentifier == defaultListID,
            isReadOnly: !calendar.allowsContentModifications
        )
    }
}

extension ReminderAlarm {
    /// `nil` for location alarms, which this server doesn't model.
    init?(_ alarm: EKAlarm) {
        guard alarm.structuredLocation == nil else { return nil }
        if let date = alarm.absoluteDate {
            self = .at(date)
        } else {
            self = .beforeDue(minutes: Int((-alarm.relativeOffset / 60).rounded()))
        }
    }

    var eventKitAlarm: EKAlarm {
        switch self {
        case .at(let date): EKAlarm(absoluteDate: date)
        case .beforeDue(let minutes): EKAlarm(relativeOffset: TimeInterval(-minutes * 60))
        }
    }
}

extension RecurrenceRule {
    init?(_ rule: EKRecurrenceRule, timeZone: TimeZone) {
        let frequency: Frequency
        switch rule.frequency {
        case .daily: frequency = .daily
        case .weekly: frequency = .weekly
        case .monthly: frequency = .monthly
        case .yearly: frequency = .yearly
        @unknown default: return nil
        }
        var end: End?
        if let endDate = rule.recurrenceEnd?.endDate {
            end = .until(.day(of: endDate, in: timeZone))
        } else if let count = rule.recurrenceEnd?.occurrenceCount, count > 0 {
            end = .count(count)
        }
        self.init(
            frequency: frequency,
            interval: rule.interval,
            daysOfWeek: (rule.daysOfTheWeek ?? []).compactMap { Weekday(eventKitValue: $0.dayOfTheWeek.rawValue) },
            daysOfMonth: (rule.daysOfTheMonth ?? []).map(\.intValue),
            end: end
        )
    }

    func eventKitRule(timeZone: TimeZone) -> EKRecurrenceRule {
        let frequency: EKRecurrenceFrequency =
            switch self.frequency {
            case .daily: .daily
            case .weekly: .weekly
            case .monthly: .monthly
            case .yearly: .yearly
            }
        let end: EKRecurrenceEnd? =
            switch self.end {
            case .until(let until):
                // The last day is inclusive, so the rule ends at the last second of it.
                EKRecurrenceEnd(end: until.endDate(in: timeZone).addingTimeInterval(-1))
            case .count(let count): EKRecurrenceEnd(occurrenceCount: count)
            case nil: nil
            }
        let days = daysOfWeek.compactMap { EKWeekday(rawValue: $0.eventKitValue).map(EKRecurrenceDayOfWeek.init) }
        return EKRecurrenceRule(
            recurrenceWith: frequency,
            interval: max(interval, 1),
            daysOfTheWeek: days.isEmpty ? nil : days,
            daysOfTheMonth: daysOfMonth.isEmpty ? nil : daysOfMonth.map(NSNumber.init),
            monthsOfTheYear: nil,
            weeksOfTheYear: nil,
            daysOfTheYear: nil,
            setPositions: nil,
            end: end
        )
    }
}
