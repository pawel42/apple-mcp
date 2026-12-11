import Foundation

/// A whole day without a time (an all-day reminder or event), or an exact moment.
///
/// The text form is ISO 8601: `2026-12-24` for a day, `2026-12-24T09:30` for a local time.
/// Times may also carry `Z` or an offset such as `+01:00`; they are converted to local time.
public enum DateOrDateTime: Sendable, Hashable {
    case date(year: Int, month: Int, day: Int)
    case dateTime(Date)

    public var isAllDay: Bool {
        if case .date = self { return true }
        return false
    }
}

// MARK: - Instants

extension DateOrDateTime {
    /// The whole day, in `timeZone`, that contains `date`.
    public static func day(of date: Date, in timeZone: TimeZone = .current) -> DateOrDateTime {
        let parts = calendar(timeZone).dateComponents([.year, .month, .day], from: date)
        return .date(year: parts.year ?? 1, month: parts.month ?? 1, day: parts.day ?? 1)
    }

    /// The first instant covered: midnight for a day, the moment itself for a time.
    public func startDate(in timeZone: TimeZone = .current) -> Date {
        switch self {
        case .date(let year, let month, let day):
            let components = DateComponents(year: year, month: month, day: day)
            return Self.calendar(timeZone).date(from: components) ?? .distantPast
        case .dateTime(let date):
            return date
        }
    }

    /// The exclusive end of what is covered: the next midnight for a day, one second after a time.
    public func endDate(in timeZone: TimeZone = .current) -> Date {
        switch self {
        case .date:
            let calendar = Self.calendar(timeZone)
            return calendar.date(byAdding: .day, value: 1, to: startDate(in: timeZone)) ?? .distantFuture
        case .dateTime(let date):
            return date.addingTimeInterval(1)
        }
    }
}

// MARK: - Date components

extension DateOrDateTime {
    /// Reads components as stored by EventKit: no hour means a whole day, and components without
    /// a time zone are floating, so they are read in `timeZone`.
    public init?(_ components: DateComponents, timeZone: TimeZone = .current) {
        guard let year = components.year, let month = components.month, let day = components.day else { return nil }
        guard components.hour != nil else {
            self = .date(year: year, month: month, day: day)
            return
        }
        guard let date = Self.calendar(components.timeZone ?? timeZone).date(from: components) else { return nil }
        self = .dateTime(date)
    }

    /// Gregorian components as EventKit expects them: year, month and day for a whole day,
    /// plus hour, minute, second and time zone for a time.
    public func dateComponents(in timeZone: TimeZone = .current) -> DateComponents {
        let calendar = Self.calendar(timeZone)
        switch self {
        case .date(let year, let month, let day):
            return DateComponents(calendar: calendar, year: year, month: month, day: day)
        case .dateTime(let date):
            var components = calendar.dateComponents([.year, .month, .day, .hour, .minute, .second], from: date)
            components.calendar = calendar
            components.timeZone = timeZone
            return components
        }
    }

    static func calendar(_ timeZone: TimeZone) -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        return calendar
    }
}

// MARK: - ISO 8601 text

extension DateOrDateTime {
    /// Parses `YYYY-MM-DD`, or `YYYY-MM-DDTHH:MM[:SS[.fff]]` with an optional `Z` or `±HH:MM`.
    /// A time without an offset is local to `timeZone`. Returns `nil` for anything else,
    /// including dates that don't exist such as `2026-02-30`.
    public init?(iso8601 text: String, timeZone: TimeZone = .current) {
        var scanner = ISO8601Scanner(text)
        guard let year = scanner.digits(4), scanner.skip("-"),
            let month = scanner.digits(2), scanner.skip("-"),
            let day = scanner.digits(2)
        else { return nil }

        let dayComponents = DateComponents(year: year, month: month, day: day)
        guard dayComponents.isValidDate(in: Self.calendar(timeZone)) else { return nil }
        if scanner.isAtEnd {
            self = .date(year: year, month: month, day: day)
            return
        }

        guard scanner.skip("T") || scanner.skip("t") || scanner.skip(" "),
            let hour = scanner.digits(2), hour < 24, scanner.skip(":"),
            let minute = scanner.digits(2), minute < 60
        else { return nil }
        var second = 0
        if scanner.skip(":") {
            guard let value = scanner.digits(2), value < 60 else { return nil }
            second = value
            if scanner.skip(".") { scanner.skipDigits() }
        }
        guard let zone = scanner.timeZone(default: timeZone), scanner.isAtEnd else { return nil }

        var components = dayComponents
        components.hour = hour
        components.minute = minute
        components.second = second
        guard let date = Self.calendar(zone).date(from: components) else { return nil }
        self = .dateTime(date)
    }

    /// `YYYY-MM-DD` for a day; `YYYY-MM-DDTHH:MM` (with `:SS` when non-zero) in `timeZone` for a time.
    public func iso8601String(in timeZone: TimeZone = .current) -> String {
        switch self {
        case .date(let year, let month, let day):
            return Self.dayString(year: year, month: month, day: day)
        case .dateTime(let date):
            let parts = Self.calendar(timeZone).dateComponents(
                [.year, .month, .day, .hour, .minute, .second], from: date)
            var text = Self.dayString(year: parts.year ?? 0, month: parts.month ?? 0, day: parts.day ?? 0)
            text += "T" + Self.pad(parts.hour ?? 0) + ":" + Self.pad(parts.minute ?? 0)
            if let second = parts.second, second != 0 { text += ":" + Self.pad(second) }
            return text
        }
    }

    private static func dayString(year: Int, month: Int, day: Int) -> String {
        pad(year, width: 4) + "-" + pad(month) + "-" + pad(day)
    }

    private static func pad(_ value: Int, width: Int = 2) -> String {
        let digits = String(value)
        return digits.count >= width ? digits : String(repeating: "0", count: width - digits.count) + digits
    }
}

/// Reads the fixed-width parts of an ISO 8601 timestamp.
private struct ISO8601Scanner {
    private let bytes: [UInt8]
    private var index = 0

    init(_ text: String) {
        bytes = Array(text.utf8)
    }

    var isAtEnd: Bool { index == bytes.count }

    mutating func skip(_ character: Character) -> Bool {
        guard let ascii = character.asciiValue, index < bytes.count, bytes[index] == ascii else { return false }
        index += 1
        return true
    }

    mutating func digits(_ count: Int) -> Int? {
        guard index + count <= bytes.count else { return nil }
        var value = 0
        for byte in bytes[index..<(index + count)] {
            guard (UInt8(ascii: "0")...UInt8(ascii: "9")).contains(byte) else { return nil }
            value = value * 10 + Int(byte - UInt8(ascii: "0"))
        }
        index += count
        return value
    }

    mutating func skipDigits() {
        while index < bytes.count, (UInt8(ascii: "0")...UInt8(ascii: "9")).contains(bytes[index]) {
            index += 1
        }
    }

    /// Reads an optional `Z`, `±HH:MM` or `±HHMM` suffix.
    mutating func timeZone(default defaultZone: TimeZone) -> TimeZone? {
        if skip("Z") || skip("z") { return TimeZone(secondsFromGMT: 0) }
        let sign: Int
        if skip("+") {
            sign = 1
        } else if skip("-") {
            sign = -1
        } else {
            return defaultZone
        }
        guard let hours = digits(2), hours <= 23 else { return nil }
        _ = skip(":")
        guard let minutes = digits(2), minutes < 60 else { return nil }
        return TimeZone(secondsFromGMT: sign * (hours * 3600 + minutes * 60))
    }
}
