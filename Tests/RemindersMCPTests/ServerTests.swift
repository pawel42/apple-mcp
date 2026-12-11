import Foundation
import Testing

@testable import MCPCore
@testable import RemindersMCP

struct ServerTests {
    @Test func exposesElevenStrictlyTypedTools() async throws {
        let server = RemindersServer.make(reminders: FakeReminders(), lists: FakeReminders(), timeZone: .gmt)
        let transport = MemoryTransport([#"{"jsonrpc":"2.0","id":1,"method":"tools/list"}"#])
        try await server.run(transport: transport)
        guard case .array(let tools)? = transport.response(id: 1)?["result"]?["tools"] else {
            Issue.record("no tools")
            return
        }
        #expect(tools.count == 11)
        for tool in tools {
            #expect(tool["inputSchema"]?["type"] == "object")
            #expect(tool["inputSchema"]?["additionalProperties"] == false)
            let name = tool["name"]?.stringValue ?? ""
            let readOnly = name.hasPrefix("list_") || name.hasPrefix("search_") || name.hasPrefix("get_")
            #expect(tool["annotations"]?["readOnlyHint"] == .bool(readOnly), "\(name)")
            #expect(tool["annotations"]?["destructiveHint"] == .bool(name.hasPrefix("delete_")), "\(name)")
        }
    }

    @Test func instructionsNameTheTimeZone() {
        let zone = TimeZone(identifier: "Asia/Tokyo") ?? .gmt
        #expect(RemindersServer.instructions(timeZone: zone).contains("Asia/Tokyo"))
    }
}
