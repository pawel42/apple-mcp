/// Builders for the small subset of JSON Schema that tool inputs use, plus a check for unknown keys.
public enum JSONSchema {
    /// An object that accepts only the listed properties.
    public static func object(
        _ properties: [String: JSONValue],
        required: [String] = [],
        description: String? = nil
    ) -> JSONValue {
        var schema: [String: JSONValue] = [
            "type": "object",
            "properties": .object(properties),
            "additionalProperties": false,
        ]
        if !required.isEmpty { schema["required"] = .array(required.map(JSONValue.string)) }
        if let description { schema["description"] = .string(description) }
        return .object(schema)
    }

    public static func string(_ description: String, oneOf values: [String]? = nil) -> JSONValue {
        var schema: [String: JSONValue] = ["type": "string", "description": .string(description)]
        if let values { schema["enum"] = .array(values.map(JSONValue.string)) }
        return .object(schema)
    }

    public static func integer(_ description: String, minimum: Int? = nil, maximum: Int? = nil) -> JSONValue {
        var schema: [String: JSONValue] = ["type": "integer", "description": .string(description)]
        if let minimum { schema["minimum"] = .number(Double(minimum)) }
        if let maximum { schema["maximum"] = .number(Double(maximum)) }
        return .object(schema)
    }

    public static func boolean(_ description: String) -> JSONValue {
        ["type": "boolean", "description": .string(description)]
    }

    public static func array(
        of items: JSONValue,
        _ description: String? = nil,
        minItems: Int? = nil,
        maxItems: Int? = nil
    ) -> JSONValue {
        var schema: [String: JSONValue] = ["type": "array", "items": items]
        if let description { schema["description"] = .string(description) }
        if let minItems { schema["minItems"] = .number(Double(minItems)) }
        if let maxItems { schema["maxItems"] = .number(Double(maxItems)) }
        return .object(schema)
    }

    /// The same schema, also accepting `null`.
    public static func nullable(_ schema: JSONValue) -> JSONValue {
        guard case .object(var fields) = schema, case .string(let type)? = fields["type"] else { return schema }
        fields["type"] = [.string(type), "null"]
        if case .array(let values)? = fields["enum"] { fields["enum"] = .array(values + [.null]) }
        return .object(fields)
    }

    /// The path of the first key in `value` that `schema` doesn't declare, such as `reminders[0].due_date`.
    ///
    /// Decoding ignores unknown keys, so without this check a misspelt argument would be dropped silently.
    public static func firstUnknownKey(in value: JSONValue, schema: JSONValue, path: String = "") -> String? {
        switch value {
        case .object(let fields):
            guard case .object(let properties)? = schema["properties"] else { return nil }
            for key in fields.keys.sorted() {
                let keyPath = path.isEmpty ? key : "\(path).\(key)"
                guard let propertySchema = properties[key] else { return keyPath }
                if let found = firstUnknownKey(in: fields[key] ?? .null, schema: propertySchema, path: keyPath) {
                    return found
                }
            }
            return nil
        case .array(let elements):
            guard let items = schema["items"] else { return nil }
            for (index, element) in elements.enumerated() {
                if let found = firstUnknownKey(in: element, schema: items, path: "\(path)[\(index)]") {
                    return found
                }
            }
            return nil
        default:
            return nil
        }
    }
}
