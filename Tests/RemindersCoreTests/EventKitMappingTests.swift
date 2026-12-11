import AppleMCPKit
import EventKit
import Testing

@testable import RemindersCore

struct EventKitMappingTests {
    let zone = Fixtures.berlin

    @Test(arguments: [(0, ReminderPriority.none), (1, .high), (4, .high), (5, .medium), (9, .low)])
    func mapsPriorities(_ value: Int, _ priority: ReminderPriority) {
        #expect(ReminderPriority(eventKitValue: value) == priority)
    }

    @Test func roundTripsAlarms() {
        let date = Fixtures.instant("2026-06-10T08:00")
        #expect(ReminderAlarm(ReminderAlarm.at(date).eventKitAlarm) == .at(date))
        #expect(ReminderAlarm(ReminderAlarm.beforeDue(minutes: 30).eventKitAlarm) == .beforeDue(minutes: 30))
    }

    @Test func roundTripsRecurrenceRules() throws {
        let rules = [
            RecurrenceRule(frequency: .weekly, interval: 2, daysOfWeek: [.mon, .thu], end: .count(5)),
            RecurrenceRule(
                frequency: .monthly, daysOfMonth: [1, -1], end: .until(.date(year: 2026, month: 12, day: 31))),
            RecurrenceRule(frequency: .daily),
        ]
        for rule in rules {
            let back = try #require(RecurrenceRule(rule.eventKitRule(timeZone: zone), timeZone: zone))
            #expect(back == rule)
        }
    }
}

struct ReminderKitRuntimeTests {
    @objc(RemindersMCPTestHashtag) final class FakeHashtag: NSObject {
        @objc var name: String? = "home"
    }

    @Test func readsAnyCollectionShape() {
        let a = NSObject()
        let b = NSObject()
        #expect(ReminderKitRuntime.objects(in: NSArray(array: [a, b])).count == 2)
        #expect(ReminderKitRuntime.objects(in: NSDictionary(dictionary: ["k": a])).count == 1)
        #expect(ReminderKitRuntime.objects(in: nil).isEmpty)
        #expect(ReminderKitRuntime.flattened(NSDictionary(dictionary: ["x": [a, b], "y": [a]])).count == 3)
    }

    @Test func checksMethodsBeforeHandingOutAView() throws {
        let runtime = try #require(ReminderKitRuntime())
        let view: any REMHashtagAPI = try runtime.view(FakeHashtag(), as: (any REMHashtagAPI).self)
        #expect(view.name == "home")
        #expect(throws: ReminderKitError.missingMethod("name")) {
            let _: any REMHashtagAPI = try runtime.view(NSObject(), as: (any REMHashtagAPI).self)
        }
    }
}
