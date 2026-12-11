import Foundation

@testable import MCPCore

/// A transport fed from a script of messages that records what the server sends back.
final class MemoryTransport: MessageTransport, @unchecked Sendable {
    private let lock = NSLock()
    private var sent: [Data] = []
    private let stream: AsyncThrowingStream<Data, any Error>
    private let input: AsyncThrowingStream<Data, any Error>.Continuation

    init(_ messages: [String]) {
        let (stream, input) = AsyncThrowingStream<Data, any Error>.makeStream()
        self.stream = stream
        self.input = input
        for message in messages {
            input.yield(Data(message.utf8))
        }
        input.finish()
    }

    func incomingMessages() -> AsyncThrowingStream<Data, any Error> { stream }

    func send(_ message: Data) throws {
        lock.withLock { sent.append(message) }
    }

    var responses: [JSONValue] {
        lock.withLock { sent }.compactMap { try? JSONDecoder().decode(JSONValue.self, from: $0) }
    }

    func response(id: Int) -> JSONValue? {
        responses.first { $0["id"] == .number(Double(id)) }
    }
}
