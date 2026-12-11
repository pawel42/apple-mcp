import Foundation

/// The JSON conventions for tool arguments and results: snake_case keys, no pretty-printing,
/// and readable error messages.
public enum ToolCoding {
    public static func decode<T: Decodable>(_ type: T.Type, from arguments: JSONValue) throws -> T {
        let data = try JSONEncoder().encode(arguments)
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        return try decoder.decode(type, from: data)
    }

    public static func encode(_ value: some Encodable) throws -> String {
        let encoder = JSONEncoder()
        encoder.keyEncodingStrategy = .convertToSnakeCase
        encoder.outputFormatting = [.withoutEscapingSlashes]
        return String(decoding: try encoder.encode(value), as: UTF8.self)
    }

    /// A one-line explanation of `error` that tells the model what to fix.
    public static func describe(_ error: any Error) -> String {
        switch error {
        case let error as DecodingError:
            return describe(error)
        case let error as any LocalizedError:
            return error.errorDescription ?? String(describing: error)
        default:
            return String(describing: error)
        }
    }

    private static func describe(_ error: DecodingError) -> String {
        switch error {
        case .keyNotFound(let key, let context):
            return "missing '\(path(context.codingPath + [key]))'"
        case .typeMismatch(let type, let context):
            return "'\(path(context.codingPath))' must be \(typeName(type))"
        case .valueNotFound(let type, let context):
            return "'\(path(context.codingPath))' must be \(typeName(type)), not null"
        case .dataCorrupted(let context):
            let location = context.codingPath.isEmpty ? "" : "'\(path(context.codingPath))': "
            return location + context.debugDescription
        @unknown default:
            return String(describing: error)
        }
    }

    /// Renders a coding path the way the caller wrote it, for example `reminders[0].due_date`.
    static func path(_ codingPath: [any CodingKey]) -> String {
        var result = ""
        for key in codingPath {
            if let index = key.intValue {
                result += "[\(index)]"
            } else {
                result += (result.isEmpty ? "" : ".") + snakeCase(key.stringValue)
            }
        }
        return result.isEmpty ? "arguments" : result
    }

    private static func snakeCase(_ name: String) -> String {
        var result = ""
        for character in name {
            if character.isUppercase {
                result += "_" + character.lowercased()
            } else {
                result.append(character)
            }
        }
        return result
    }

    private static func typeName(_ type: Any.Type) -> String {
        switch type {
        case is String.Type: "a string"
        case is Bool.Type: "true or false"
        case is Int.Type, is Double.Type: "a number"
        case is [Any].Type: "an array"
        default: "a \(type)"
        }
    }
}
