import AppleMCPKit
import Foundation
import Testing

@testable import RemindersCore

struct ReminderFilterTests {
    let now = Fixtures.instant("2026-06-10T12:00")
    let reminders = [
        Fixtures.reminder("today-all-day", due: "2026-06-10"),
        Fixtures.reminder("yesterday", due: "2026-06-09"),
        Fixtures.reminder("this-morning", due: "2026-06-10T09:00"),
        Fixtures.reminder("this-afternoon", due: "2026-06-10T15:00", priority: .high),
        Fixtures.reminder("tomorrow", due: "2026-06-11"),
        Fixtures.reminder("undated", priority: .high),
        Fixtures.reminder("done", due: "2026-06-09", completed: "2026-06-09T18:00"),
    ]

    private func ids(_ query: ReminderQuery) -> [String] {
        let filter = ReminderFilter(query: query, now: now, timeZone: Fixtures.berlin)
        return filter.page(of: reminders.filter(filter.matchesBasics).filter(filter.matchesExtras)).map(\.id)
    }

    @Test func todayIncludesOverdueAndSortsByDue() {
        #expect(ids(ReminderQuery(view: .today)) == ["yesterday", "today-all-day", "this-morning", "this-afternoon"])
    }

    @Test func overdueComparesDaysByDayAndTimesByTime() {
        #expect(ids(ReminderQuery(view: .overdue)) == ["yesterday", "this-morning"])
    }

    @Test func scheduledNeedsADueDateAndViewsImplyOpen() {
        #expect(ids(ReminderQuery(view: .scheduled, status: .completed)).count == 5)
    }

    @Test func dueRangesIncludeWholeDays() {
        let range = ReminderQuery(dueFrom: Fixtures.date("2026-06-10"), dueTo: Fixtures.date("2026-06-10"))
        #expect(ids(range) == ["today-all-day", "this-morning", "this-afternoon"])
        let timed = ReminderQuery(dueFrom: Fixtures.date("2026-06-10T10:00"))
        #expect(ids(timed) == ["this-afternoon", "tomorrow"])
    }

    @Test func statusAndCompletionDates() {
        #expect(ids(ReminderQuery(status: .completed)) == ["done"])
        #expect(ids(ReminderQuery(status: .all)).count == 7)
        #expect(ids(ReminderQuery(status: .completed, completedFrom: Fixtures.date("2026-06-10"))).isEmpty)
    }

    @Test func undatedRemindersSortLastAndPriorityBreaksTies() {
        #expect(ids(ReminderQuery()).last == "undated")
        #expect(ids(ReminderQuery(sort: .priority)).prefix(2) == ["this-afternoon", "undated"])
    }

    @Test func pagesWithOffsetAndLimit() {
        #expect(ids(ReminderQuery(limit: 2, offset: 1)) == ["today-all-day", "this-morning"])
    }

    @Test func textMatchingIgnoresCaseAndAccents() {
        let cafe = Fixtures.reminder("cafe", title: "Café run", notes: "Bring the KeepCup")
        let filter = ReminderFilter(query: ReminderQuery(text: "CAFE"), now: now, timeZone: Fixtures.berlin)
        #expect(filter.matchesBasics(cafe))
        #expect(ReminderFilter(query: ReminderQuery(text: "keepcup"), now: now).matchesBasics(cafe))
        #expect(!ReminderFilter(query: ReminderQuery(text: "tea"), now: now).matchesBasics(cafe))
    }

    @Test func extrasMatchTagsWithoutCaseOrHash() {
        let tagged = Fixtures.reminder("t", tags: ["Home"], flagged: true, parent: "p")
        let query = ReminderQuery(view: .flagged, tags: ["#home", "work"], parentID: "p")
        let filter = ReminderFilter(query: query, now: now)
        #expect(filter.needsExtras)
        #expect(filter.matchesExtras(tagged))
        #expect(!filter.matchesExtras(Fixtures.reminder("u", tags: ["garden"], flagged: true, parent: "p")))
        #expect(!ReminderFilter(query: ReminderQuery(), now: now).needsExtras)
    }
}
