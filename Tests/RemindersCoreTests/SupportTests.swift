import CoreGraphics
import Foundation
import Testing

@testable import RemindersCore

struct NamedReferenceTests {
    let lists = [
        ReminderList(id: "1", name: "Home", accountName: "", isDefault: false, isReadOnly: false),
        ReminderList(id: "2", name: "home", accountName: "", isDefault: false, isReadOnly: false),
        ReminderList(id: "3", name: "Work", accountName: "", isDefault: false, isReadOnly: false),
    ]

    @Test func matchesIdsFirstThenNamesIgnoringCase() throws {
        #expect(try lists.resolve("3").name == "Work")
        #expect(try lists.resolve(" WORK ").id == "3")
        #expect(throws: RemindersError.ambiguousList("Home", matches: ["1", "2"])) { try lists.resolve("Home") }
        #expect(throws: RemindersError.listNotFound("Garden")) { try lists.resolve("Garden") }
    }
}

struct TagNameTests {
    @Test func cleansNames() throws {
        #expect(try TagName.clean("  #Home ") == "Home")
        #expect(TagName.key("##HOME") == "home")
        #expect(throws: RemindersError.self) { try TagName.clean("two words") }
        #expect(throws: RemindersError.self) { try TagName.clean("#") }
    }
}

struct ListColorTests {
    @Test func acceptsNamesAndHex() throws {
        #expect(try ListColor.normalize("Blue") == "#007AFF")
        #expect(try ListColor.normalize("abcdef") == "#ABCDEF")
        #expect(throws: RemindersError.self) { try ListColor.normalize("#abc") }
    }

    @Test func convertsThroughCGColor() {
        #expect(ListColor.hex(of: ListColor.cgColor(hex: "#30B0C7")) == "#30B0C7")
        #expect(ListColor.hex(of: nil) == nil)
    }
}
