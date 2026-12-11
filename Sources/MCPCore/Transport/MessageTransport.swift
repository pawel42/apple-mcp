import Foundation

/// Carries whole JSON-RPC messages between client and server.
public protocol MessageTransport: Sendable {
    /// Inbound messages, one per element. The sequence ends when the client disconnects.
    func incomingMessages() -> AsyncThrowingStream<Data, any Error>

    /// Sends one outbound message. Safe to call from several tasks at once.
    func send(_ message: Data) throws
}
