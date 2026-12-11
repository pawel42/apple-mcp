import Foundation
import Testing

@testable import MCPCore

struct JSONValueTests {
    @Test func roundTripsAndWritesWholeNumbersWithoutFraction() throws {
        let text = #"{"a":[1,2.5,true,null,"x"],"b":{"c":-3}}"#
        let value = try JSONDecoder().decode(JSONValue.self, from: Data(text.utf8))
        #expect(value["a"] == [1, 2.5, true, nil, "x"])
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        #expect(String(decoding: try encoder.encode(value), as: UTF8.self) == text)
    }
}

struct ToolCodingTests {
    struct Item: Decodable {
        var title: String
        var dueDate: String?
    }

    struct Batch: Decodable {
        var reminders: [Item]
        var limit: Int?
    }

    struct Result: Encodable {
        var nextOffset: Int?
        var readOnly = true
        var link = "https://example.com/a"
    }

    @Test func decodesSnakeCaseKeys() throws {
        let batch = try ToolCoding.decode(Batch.self, from: ["reminders": [["title": "a", "due_date": "2026-01-01"]]])
        #expect(batch.reminders.first?.dueDate == "2026-01-01")
    }

    @Test func describesDecodingErrorsWithTheCallersPath() {
        #expect(message(["reminders": [["title": "a"], ["due_date": "x"]]]) == "missing 'reminders[1].title'")
        #expect(message(["reminders": [], "limit": "ten"]) == "'limit' must be a number")
        #expect(message(["reminders": [["title": nil]]]) == "'reminders[0].title' must be a string, not null")
    }

    @Test func encodesCompactSnakeCaseWithoutEscapedSlashes() throws {
        let text = try ToolCoding.encode(Result())
        #expect(
            try JSONDecoder().decode(JSONValue.self, from: Data(text.utf8)) == [
                "read_only": true, "link": "https://example.com/a",
            ])
        #expect(text.contains("https://example.com/a") && !text.contains(" "))
    }

    private func message(_ arguments: JSONValue) -> String {
        do {
            _ = try ToolCoding.decode(Batch.self, from: arguments)
            return "decoded"
        } catch {
            return ToolCoding.describe(error)
        }
    }
}

struct JSONSchemaTests {
    let schema = JSONSchema.object(
        [
            "reminders": JSONSchema.array(
                of: JSONSchema.object([
                    "title": JSONSchema.string("Title."),
                    "repeat": JSONSchema.nullable(JSONSchema.object(["frequency": JSONSchema.string("How often.")])),
                ])
            ),
            "status": JSONSchema.nullable(JSONSchema.string("Status.", oneOf: ["open", "done"])),
        ],
        required: ["reminders"]
    )

    @Test func buildsStrictObjects() {
        #expect(schema["additionalProperties"] == false)
        #expect(schema["required"] == ["reminders"])
    }

    @Test func nullableAddsNullToTypeAndEnum() {
        #expect(schema["properties"]?["status"]?["type"] == ["string", "null"])
        #expect(schema["properties"]?["status"]?["enum"] == ["open", "done", nil])
    }

    @Test func findsTheFirstUnknownKey() {
        #expect(JSONSchema.firstUnknownKey(in: ["reminders": [["title": "a"]], "status": nil], schema: schema) == nil)
        #expect(JSONSchema.firstUnknownKey(in: ["reminder": []], schema: schema) == "reminder")
        #expect(
            JSONSchema.firstUnknownKey(
                in: ["reminders": [["title": "a"], ["title": "b", "due_date": "x"]]], schema: schema)
                == "reminders[1].due_date")
        #expect(
            JSONSchema.firstUnknownKey(in: ["reminders": [["repeat": ["every": "day"]]]], schema: schema)
                == "reminders[0].repeat.every")
    }
}
