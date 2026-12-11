import AppleMCPKit
import Foundation
import Testing

@testable import RemindersCore

struct WritePlannerTests {
    static let inbox = ReminderList(
        id: "inbox", name: "Inbox", accountName: "iCloud", isDefault: true, isReadOnly: false)
    static let work = ReminderList(
        id: "work", name: "Work", accountName: "iCloud", isDefault: false, isReadOnly: false,
        sections: [ReminderSection(id: "s1", name: "Errands")]
    )
    static let shared = ReminderList(
        id: "shared", name: "Shared", accountName: "iCloud", isDefault: false, isReadOnly: true)

    static let parent = Fixtures.reminder("P", list: "work")
    static let child = Fixtures.reminder("S", list: "work", parent: "P")
    static let doneChild = Fixtures.reminder("S2", list: "work", completed: "2026-06-01T10:00", parent: "P")
    static let other = Fixtures.reminder("O", list: "inbox")

    func planner(extras: Bool = true) -> WritePlanner {
        let context = WriteContext(
            lists: [Self.inbox, Self.work, Self.shared],
            reminders: Dictionary(
                uniqueKeysWithValues: [Self.parent, Self.child, Self.doneChild, Self.other].map { ($0.id, $0) }),
            subtaskIDs: ["P": ["S", "S2"]],
            extrasAvailable: extras
        )
        var planner = WritePlanner(context: context)
        planner.loadImage = { _ in ImageFile(data: Data([1]), typeIdentifier: "public.png", width: 1, height: 1) }
        return planner
    }

    // MARK: - Create

    @Test func newRemindersGoToTheDefaultList() throws {
        let plan = try #require(try planner().planCreate([ReminderDraft(title: "  Buy milk ")]).first)
        #expect(plan.listID == "inbox")
        #expect(plan.draft.title == "Buy milk")
        #expect(plan.extras.isEmpty)
    }

    @Test func subtasksGoToTheirParentsList() throws {
        let plan = try #require(try planner().planCreate([ReminderDraft(title: "Step", parentID: "P")]).first)
        #expect(plan.listID == "work")
        #expect(plan.extras.parentID == .set("P"))
    }

    @Test func rejectsInvalidPlacements() {
        #expect(throws: RemindersError.self) { try planner().planCreate([ReminderDraft(title: "x", parentID: "S")]) }
        #expect(throws: RemindersError.self) {
            try planner().planCreate([ReminderDraft(title: "x", list: "Inbox", parentID: "P")])
        }
        #expect(throws: RemindersError.listReadOnly("Shared")) {
            try planner().planCreate([ReminderDraft(title: "x", list: "shared")])
        }
        #expect(throws: RemindersError.invalidInput("Reminder titles can't be empty.")) {
            try planner().planCreate([ReminderDraft(title: " ")])
        }
    }

    @Test func resolvesSectionsAndCleansTags() throws {
        let draft = ReminderDraft(
            title: "x", list: "work", isFlagged: true, tags: ["#Home", "errands"], section: "errands")
        let plan = try #require(try planner().planCreate([draft]).first)
        #expect(plan.extras.sectionID == .set("s1"))
        #expect(plan.extras.tags?.replacement == ["Home", "errands"])
        #expect(plan.extras.isFlagged == true)
        #expect(throws: RemindersError.self) {
            try planner().planCreate([ReminderDraft(title: "x", tags: ["two words"])])
        }
    }

    @Test func linksGoWhereTheRemindersAppShowsThem() throws {
        let url = URL(string: "https://example.com")
        let draft = ReminderDraft(title: "x", url: url)
        let withExtras = try #require(try planner().planCreate([draft]).first)
        #expect(withExtras.draft.url == nil)
        #expect(withExtras.extras.url == .set(url ?? URL(fileURLWithPath: "/")))
        let without = try #require(try planner(extras: false).planCreate([draft]).first)
        #expect(without.draft.url == url)
        #expect(without.extras.isEmpty)
    }

    @Test func extrasNeedReminderKit() {
        #expect(throws: RemindersError.featureUnavailable(WritePlanner.extrasFeature)) {
            try planner(extras: false).planCreate([ReminderDraft(title: "x", isFlagged: true)])
        }
    }

    @Test func limitsImagesPerCall() {
        let paths = Array(repeating: "/tmp/a.png", count: ReminderLimits.imagesPerWrite + 1)
        #expect(throws: RemindersError.self) {
            try planner().planCreate([ReminderDraft(title: "x", imagePaths: paths)])
        }
    }

    // MARK: - Update

    @Test func completingAParentCompletesItsOpenSubtasks() throws {
        var update = ReminderUpdate(id: "P")
        update.isCompleted = true
        let plan = try planner().planUpdate([update])
        #expect(plan.eventKit.map(\.update.id) == ["P", "S"])
        #expect(plan.eventKit.last?.update.isCompleted == true)
    }

    @Test func movingAParentMovesItsSubtasks() throws {
        var update = ReminderUpdate(id: "P")
        update.list = "Inbox"
        let plan = try planner().planUpdate([update])
        #expect(plan.eventKit.map(\.listID) == ["inbox", "inbox", "inbox"])
        #expect(plan.extras.isEmpty)
    }

    @Test func movingASubtaskAloneMakesItTopLevel() throws {
        var update = ReminderUpdate(id: "S")
        update.list = "inbox"
        let plan = try planner().planUpdate([update])
        #expect(plan.eventKit.first?.listID == "inbox")
        #expect(plan.extras.first?.parentID == .clear)
        #expect(plan.extras.first?.listID == "inbox")
    }

    @Test func reparentingMovesTheReminderToItsNewParentsList() throws {
        var update = ReminderUpdate(id: "O")
        update.parentID = .set("P")
        let plan = try planner().planUpdate([update])
        #expect(plan.eventKit.first?.listID == "work")
        #expect(plan.extras.first?.parentID == .set("P"))
    }

    @Test func rejectsInvalidParents() {
        for (id, parent) in [("O", "O"), ("O", "S"), ("P", "O")] {
            var update = ReminderUpdate(id: id)
            update.parentID = .set(parent)
            #expect(throws: RemindersError.self) { try planner().planUpdate([update]) }
        }
    }

    @Test func extrasOnlyUpdatesSkipEventKit() throws {
        var update = ReminderUpdate(id: "O")
        update.isFlagged = true
        update.url = .set(URL(fileURLWithPath: "/x"))
        let plan = try planner().planUpdate([update])
        #expect(plan.eventKit.isEmpty)
        #expect(plan.extras.first?.isFlagged == true)
        #expect(plan.extras.first?.url.newValue != nil)
    }

    @Test func rejectsAmbiguousUpdates() {
        var tags = ReminderUpdate(id: "O")
        tags.tags = ["a"]
        tags.addTags = ["b"]
        #expect(throws: RemindersError.self) { try planner().planUpdate([tags]) }
        #expect(throws: RemindersError.self) {
            try planner().planUpdate([ReminderUpdate(id: "O"), ReminderUpdate(id: "O")])
        }
        #expect(throws: RemindersError.reminderNotFound("nope")) {
            try planner().planUpdate([ReminderUpdate(id: "nope")])
        }
    }
}
