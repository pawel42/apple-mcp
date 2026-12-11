/// The outcome of a tool call: text for the model, flagged as an error when the call failed.
public struct ToolResult: Encodable, Sendable, Equatable {
    public struct Content: Encodable, Sendable, Equatable {
        public let type = "text"
        public let text: String

        private enum CodingKeys: String, CodingKey {
            case type, text
        }
    }

    public let content: [Content]
    /// Omitted when the call succeeded.
    public let isError: Bool?

    public static func text(_ text: String) -> ToolResult {
        ToolResult(content: [Content(text: text)], isError: nil)
    }

    public static func error(_ message: String) -> ToolResult {
        ToolResult(content: [Content(text: message)], isError: true)
    }

    /// The text of the first content block, which is all these tools return.
    public var text: String { content.first?.text ?? "" }
}
