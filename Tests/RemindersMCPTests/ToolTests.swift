import AppleMCPKit
import Foundation
import Testing

@testable import MCPCore
@testable import RemindersCore
@testable import RemindersMCP

struct ToolTests {
    let zone = TimeZone(identifier: "Europe/Berlin") ?? .gmt
    let fake = FakeReminders()

    private func call(_ name: String, _ arguments: JSONValue) async -> ToolResult {
        let tools = RemindersServer.tools(reminders: fake, lists: fake, timeZone: zone)
        guard let tool = tools.first(where: { $0.definition.name == name }) else { return .error("no tool \(name)") }
        return await tool.call(arguments: arguments)
    }

    private func json(_ result: ToolResult) -> JSONValue? {
        try? JSONDecoder().decode(JSONValue.self, from: Data(result.text.utf8))
    }

    // MARK: - Search

    @Test func searchTurnsArgumentsIntoAQuery() async throws {
        await fake.store((0..<5).map { Reminder(id: "\($0)", title: "R\($0)", listID: "l", listName: "L") })
        let result = await call(
            "search_reminders",
            [
                "view": "Today", "lists": ["Work"], "tags": ["#home"], "due_to": "2026-06-10", "priority": "high",
                "query": "milk", "limit": 2, "offset": 1, "sort": "created",
            ])
        let query = try #require(await fake.queries.first)
        #expect(query.view == .today)
        #expect(query.lists == ["Work"])
        #expect(query.tags == ["#home"])
        #expect(query.dueTo == .date(year: 2026, month: 6, day: 10))
        #expect(query.priority == .high)
        #expect(query.text == "milk")
        #expect(query.sort == .created)
        #expect(query.limit == 2 && query.offset == 1)
        #expect(json(result)?["total"] == 5)
        #expect(json(result)?["next_offset"] == 3)
    }

    @Test func searchExplainsBadArguments() async {
        #expect(
            await call("search_reminders", ["view": "tomorrow"]).text
                == "'view' must be one of: today, scheduled, flagged, overdue.")
        #expect(
            await call("search_reminders", ["due_from": "next week"]).text
                == "'due_from' must be YYYY-MM-DD or YYYY-MM-DDTHH:MM, not 'next week'.")
        #expect(await call("search_reminders", ["limit": 0]).isError == true)
        #expect(await call("search_reminders", ["text": "milk"]).text.contains("unknown 'text'"))
    }

    // MARK: - Output

    @Test func summariesLeaveOutDefaultsAndShortenNotes() async throws {
        await fake.store([
            Reminder(id: "1", title: "Plain", listID: "l", listName: "Inbox"),
            Reminder(
                id: "2", title: "Full", notes: String(repeating: "n", count: 300), listID: "l", listName: "Inbox",
                due: .date(year: 2026, month: 6, day: 10), start: .date(year: 2026, month: 6, day: 10),
                priority: .low, isFlagged: true, tags: ["home"], imageCount: 2),
        ])
        let reminders = json(await call("search_reminders", [:]))?["reminders"]
        guard case .array(let items)? = reminders, case .object(let plain)? = items.first else {
            Issue.record("no reminders")
            return
        }
        #expect(Set(plain.keys) == ["id", "title", "list"])
        let full = items.last
        #expect(full?["notes"]?.stringValue?.count == ReminderOutput.summaryNotesLength + 1)
        #expect(full?["due"] == "2026-06-10")
        #expect(full?["start"] == nil)
        #expect(full?["priority"] == "low")
        #expect(full?["flagged"] == true)
        #expect(full?["images"] == 2)
    }

    // MARK: - Create

    @Test func createBuildsDraftsAndReportsWarnings() async throws {
        let result = await call(
            "create_reminders",
            [
                "reminders": [
                    [
                        "title": "Water plants", "list": "Home", "due": "2026-06-10T18:00", "priority": "medium",
                        "flagged": true, "tags": ["garden"], "url": "https://example.com", "parent": "P",
                        "alarms": [["before_due_minutes": 15], ["at": "2026-06-10T17:00"]],
                        "repeat": ["frequency": "weekly", "days_of_week": ["sat"], "until": "2026-12-31"],
                    ]
                ]
            ])
        #expect(result.isError == nil)
        #expect(json(result)?["warnings"] == ["partly done"])
        let draft = try #require(await fake.drafts.first)
        #expect(draft.list == "Home" && draft.parentID == "P" && draft.isFlagged && draft.tags == ["garden"])
        #expect(draft.due?.iso8601String(in: zone) == "2026-06-10T18:00")
        #expect(draft.alarms.first == .beforeDue(minutes: 15))
        #expect(draft.recurrence?.daysOfWeek == [.sat])
        #expect(draft.recurrence?.end == .until(.date(year: 2026, month: 12, day: 31)))
        #expect(draft.url?.absoluteString == "https://example.com")
    }

    @Test func createNamesTheItemThatIsWrong() async {
        let result = await call(
            "create_reminders", ["reminders": [["title": "ok"], ["title": "bad", "priority": "urgent"]]])
        #expect(result.text == "reminders[1]: 'priority' must be one of: none, low, medium, high.")
        #expect(
            await call("create_reminders", ["reminders": [["title": "x", "repeat": ["frequency": "daily"]]]]).text
                == "reminders[0]: A repeating reminder needs 'due'.")
        #expect(await call("create_reminders", ["reminders": []]).text == "'reminders' needs at least one item.")
    }

    // MARK: - Update

    @Test func updateTellsLeftOutFromNull() async throws {
        await fake.store([Reminder(id: "1", title: "R", listID: "l", listName: "L")])
        let result = await call(
            "update_reminders",
            [
                "reminders": [
                    [
                        "id": "1", "notes": nil, "due": "2026-06-10", "tags": nil,
                        "alarms": [["before_due_minutes": 5]],
                        "section": "Work", "parent": nil, "completed": true,
                    ]
                ]
            ])
        #expect(result.isError == nil)
        let update = try #require(await fake.updates.first)
        #expect(update.notes == .clear)
        #expect(update.url == .keep)
        #expect(update.due == .set(.date(year: 2026, month: 6, day: 10)))
        #expect(update.tags == [])
        #expect(update.alarms == [.beforeDue(minutes: 5)])
        #expect(update.section == .set("Work"))
        #expect(update.parentID == .clear)
        #expect(update.isCompleted == true)
        #expect(update.recurrence == .keep)
    }

    @Test func updateNeedsSomethingToChange() async {
        #expect(
            await call("update_reminders", ["reminders": [["id": "1"]]]).text
                == "reminders[0]: Nothing to change: give at least one field besides 'id'.")
    }

    // MARK: - Lists

    @Test func listOutputsMarkOnlyNonDefaultFlags() async throws {
        await fake.store(
            [],
            lists: [
                ReminderList(
                    id: "a", name: "Inbox", color: "#007AFF", accountName: "iCloud", isDefault: true, isReadOnly: false,
                    openCount: 4),
                ReminderList(
                    id: "b", name: "Shared", accountName: "Exchange", isDefault: false, isReadOnly: true,
                    sections: [ReminderSection(id: "s", name: "Now")]),
            ])
        let lists = json(await call("list_lists", [:]))?["lists"]
        guard case .array(let items)? = lists else {
            Issue.record("no lists")
            return
        }
        #expect(items.first?["default"] == true && items.first?["read_only"] == nil && items.first?["open"] == 4)
        #expect(items.last?["default"] == nil && items.last?["read_only"] == true)
        #expect(items.last?["sections"] == [["id": "s", "name": "Now"]])
    }

    @Test func saveListPassesTheReference() async throws {
        _ = await call("save_list", ["list": "Groceries", "name": "Shopping", "color": "green"])
        #expect(await fake.listChanges.first == ListChange(id: "Groceries", name: "Shopping", color: "green"))
    }
}
