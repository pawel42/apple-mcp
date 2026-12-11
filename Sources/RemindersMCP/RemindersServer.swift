import Foundation
import MCPCore
import RemindersCore

/// The Reminders MCP server: its identity, instructions and tools.
public enum RemindersServer {
    public static let name = "reminders-mcp"
    public static let version = "0.1.0"

    public static func make(
        reminders: any ReminderRepository,
        lists: any ReminderListRepository,
        timeZone: TimeZone = .current
    ) -> MCPServer {
        MCPServer(
            info: Implementation(name: name, title: "Apple Reminders", version: version),
            instructions: instructions(timeZone: timeZone),
            tools: tools(reminders: reminders, lists: lists, timeZone: timeZone)
        )
    }

    static func tools(
        reminders: any ReminderRepository,
        lists: any ReminderListRepository,
        timeZone: TimeZone
    ) -> [any Tool] {
        [
            ListListsTool(lists: lists),
            ListTagsTool(reminders: reminders),
            SearchRemindersTool(reminders: reminders, timeZone: timeZone),
            GetRemindersTool(reminders: reminders, timeZone: timeZone),
            CreateRemindersTool(reminders: reminders, timeZone: timeZone),
            UpdateRemindersTool(reminders: reminders, timeZone: timeZone),
            DeleteRemindersTool(reminders: reminders),
            SaveListTool(lists: lists),
            DeleteListTool(lists: lists),
            SaveSectionTool(lists: lists),
            DeleteSectionTool(lists: lists),
        ]
    }

    static func instructions(timeZone: TimeZone) -> String {
        """
        Apple Reminders on this Mac. Dates are local time (\(timeZone.identifier)): YYYY-MM-DD for a day, \
        YYYY-MM-DDTHH:MM for a time. Refer to lists and sections by name or id. Call list_tags before tagging \
        to reuse existing tags. Deleting a reminder deletes its subtasks; completing one completes its subtasks.
        """
    }
}
