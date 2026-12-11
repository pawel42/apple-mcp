import AppleMCPKit
import Foundation
import MCPCore
import RemindersCore

/// Conversions between the plain JSON values tools exchange and domain values.
/// Parsing errors name the field and say what to send instead.
enum Wire {
    static let maximumBatch = 100

    static func choice<T: RawRepresentable & CaseIterable>(_ raw: String?, _ field: String) throws(ToolError) -> T?
    where T.RawValue == String {
        guard let raw else { return nil }
        guard let value = T(rawValue: raw.trimmingCharacters(in: .whitespaces).lowercased()) else {
            throw ToolError("'\(field)' must be one of: \(T.allCases.map(\.rawValue).joined(separator: ", ")).")
        }
        return value
    }

    static func date(_ raw: String?, _ field: String, timeZone: TimeZone) throws(ToolError) -> DateOrDateTime? {
        guard let raw else { return nil }
        let date: DateOrDateTime = try date(raw, field, timeZone: timeZone)
        return date
    }

    static func date(_ raw: String, _ field: String, timeZone: TimeZone) throws(ToolError) -> DateOrDateTime {
        guard let date = DateOrDateTime(iso8601: raw, timeZone: timeZone) else {
            throw ToolError("'\(field)' must be YYYY-MM-DD or YYYY-MM-DDTHH:MM, not '\(raw)'.")
        }
        return date
    }

    static func url(_ raw: String?, _ field: String) throws(ToolError) -> URL? {
        guard let raw else { return nil }
        let url: URL = try url(raw, field)
        return url
    }

    static func url(_ raw: String, _ field: String) throws(ToolError) -> URL {
        guard let url = URL(string: raw.trimmingCharacters(in: .whitespaces)), let scheme = url.scheme, !scheme.isEmpty
        else {
            throw ToolError("'\(field)' must be a full URL, such as https://example.com.")
        }
        return url
    }

    static func batch<T>(_ items: [T], _ field: String) throws(ToolError) -> [T] {
        guard !items.isEmpty else { throw ToolError("'\(field)' needs at least one item.") }
        guard items.count <= maximumBatch else {
            throw ToolError("'\(field)' takes at most \(maximumBatch) items per call.")
        }
        return items
    }

    /// Runs `body` for item `index` of a batch, naming the item in any argument error.
    static func item<T>(_ field: String, _ index: Int, _ body: () throws -> T) throws -> T {
        do {
            return try body()
        } catch let error as ToolError {
            throw ToolError("\(field)[\(index)]: \(error.description)")
        }
    }

    /// `YYYY-MM-DD` for a day, `YYYY-MM-DDTHH:MM` for a time.
    static func text(_ date: DateOrDateTime?, timeZone: TimeZone) -> String? {
        date?.iso8601String(in: timeZone)
    }

    static func text(_ date: Date?, timeZone: TimeZone) -> String? {
        date.map { DateOrDateTime.dateTime($0).iso8601String(in: timeZone) }
    }
}

/// An optional field in an update: left out keeps it, `null` clears it, a value sets it.
enum Patch<Value: Decodable & Sendable>: Sendable {
    case keep
    case clear
    case set(Value)

    func fieldUpdate<T: Sendable>(_ transform: (Value) throws -> T) rethrows -> FieldUpdate<T> {
        switch self {
        case .keep: .keep
        case .clear: .clear
        case .set(let value): .set(try transform(value))
        }
    }
}

extension KeyedDecodingContainer {
    /// Reads a field that distinguishes "left out" from `null`.
    func decodePatch<Value: Decodable & Sendable>(_ type: Value.Type, forKey key: Key) throws -> Patch<Value> {
        guard contains(key) else { return .keep }
        if try decodeNil(forKey: key) { return .clear }
        return .set(try decode(type, forKey: key))
    }
}
