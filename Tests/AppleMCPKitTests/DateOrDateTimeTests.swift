import Foundation
import Testing

@testable import AppleMCPKit

struct DateOrDateTimeTests {
    let berlin = TimeZone(identifier: "Europe/Berlin") ?? .gmt

    @Test func parsesDays() {
        #expect(DateOrDateTime(iso8601: "2026-12-24", timeZone: berlin) == .date(year: 2026, month: 12, day: 24))
    }

    @Test(arguments: [
        "2026-02-30", "2026-13-01", "26-01-01", "2026-1-01", "2026-01-01T25:00", "2026-01-01T10",
        "2026-01-01T10:60", "2026-01-01T10:00+", "2026-01-01T10:00Zjunk", "tomorrow", "",
    ])
    func rejectsInvalidText(_ text: String) {
        #expect(DateOrDateTime(iso8601: text, timeZone: berlin) == nil)
    }

    @Test func parsesLocalTimes() throws {
        let value = try #require(DateOrDateTime(iso8601: "2026-07-01T09:30", timeZone: berlin))
        #expect(!value.isAllDay)
        #expect(value.iso8601String(in: berlin) == "2026-07-01T09:30")
    }

    @Test func convertsOffsetsToLocalTime() throws {
        let utc = try #require(DateOrDateTime(iso8601: "2026-07-01T07:30Z", timeZone: berlin))
        #expect(utc.iso8601String(in: berlin) == "2026-07-01T09:30")
        let offset = try #require(DateOrDateTime(iso8601: "2026-01-15 10:00:15.250-0500", timeZone: berlin))
        #expect(offset.iso8601String(in: berlin) == "2026-01-15T16:00:15")
    }

    @Test func aDayCoversItsWholeLengthAcrossDaylightSaving() {
        let shortDay = DateOrDateTime.date(year: 2026, month: 3, day: 29)
        #expect(shortDay.endDate(in: berlin).timeIntervalSince(shortDay.startDate(in: berlin)) == 23 * 3600)
    }

    @Test func aTimeCoversOneSecond() throws {
        let time = try #require(DateOrDateTime(iso8601: "2026-07-01T09:30", timeZone: berlin))
        #expect(time.endDate(in: berlin).timeIntervalSince(time.startDate(in: berlin)) == 1)
    }

    @Test func roundTripsThroughDateComponents() throws {
        let day = DateOrDateTime.date(year: 2026, month: 5, day: 1)
        #expect(DateOrDateTime(day.dateComponents(in: berlin), timeZone: berlin) == day)
        let time = try #require(DateOrDateTime(iso8601: "2026-05-01T09:15", timeZone: berlin))
        #expect(DateOrDateTime(time.dateComponents(in: berlin), timeZone: berlin) == time)
    }

    @Test func readsFloatingComponentsInTheGivenZone() throws {
        let floating = DateComponents(year: 2026, month: 5, day: 1, hour: 9, minute: 0)
        let value = try #require(DateOrDateTime(floating, timeZone: berlin))
        #expect(value.iso8601String(in: berlin) == "2026-05-01T09:00")
    }

    @Test func findsTheDayOfAnInstant() throws {
        let justAfterMidnight = try #require(DateOrDateTime(iso8601: "2026-05-01T00:30", timeZone: berlin))
        let instant = justAfterMidnight.startDate(in: berlin)
        #expect(DateOrDateTime.day(of: instant, in: berlin) == .date(year: 2026, month: 5, day: 1))
        #expect(DateOrDateTime.day(of: instant, in: .gmt) == .date(year: 2026, month: 4, day: 30))
    }
}
