import AppleMCPKit
import Foundation
import MCPCore
import RemindersCore
import RemindersMCP

// Become the responsible process so macOS asks for, and remembers, Reminders access for this binary
// rather than for whichever app launched it.
ResponsibilityDisclaimer.reexecuteIfNeeded()

let reminders = AppleReminders()
let launcher = ServerLauncher(
    name: RemindersServer.name,
    version: RemindersServer.version,
    summary: "An MCP server for Apple Reminders: lists, reminders, subtasks, tags, flags and sections.",
    authorize: {
        try await reminders.requestAccess()
            ? "Reminders access is on."
            : "Reminders access is off. Turn on reminders-mcp in System Settings > Privacy & Security > Reminders."
    },
    serve: {
        try await RemindersServer.make(reminders: reminders.reminders, lists: reminders.lists)
            .run(transport: StdioTransport())
    }
)
exit(await launcher.run(arguments: CommandLine.arguments))
