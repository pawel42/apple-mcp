import Testing

@testable import AppleMCPKit

struct LaunchCommandTests {
    @Test func servesWithoutArguments() {
        #expect(LaunchCommand(arguments: [String]()) == .serve)
        #expect(LaunchCommand(arguments: ["serve"]) == .serve)
    }

    @Test(arguments: ["--version", "-v", "version"])
    func recognizesVersion(_ argument: String) {
        #expect(LaunchCommand(arguments: [argument]) == .version)
    }

    @Test func recognizesOtherCommands() {
        #expect(LaunchCommand(arguments: ["authorize"]) == .authorize)
        #expect(LaunchCommand(arguments: ["-h"]) == .help)
        #expect(LaunchCommand(arguments: ["--bogus"]) == .unknown("--bogus"))
    }
}
