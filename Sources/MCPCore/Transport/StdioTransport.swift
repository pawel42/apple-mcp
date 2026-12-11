import Foundation

/// The MCP stdio transport: newline-delimited JSON on standard input and output.
///
/// Reading happens on one dedicated thread that blocks in `read(2)`, so an idle server uses no CPU.
/// Standard output carries protocol messages only; diagnostics go to standard error.
public final class StdioTransport: MessageTransport {
    private let input: Int32
    private let output: Int32
    private let writeLock = NSLock()

    public init(input: Int32 = STDIN_FILENO, output: Int32 = STDOUT_FILENO) {
        self.input = input
        self.output = output
    }

    public func incomingMessages() -> AsyncThrowingStream<Data, any Error> {
        AsyncThrowingStream { continuation in
            let reader = Thread { [input] in
                LineReader(fileDescriptor: input).run(yieldingTo: continuation)
            }
            reader.name = "mcp-stdin"
            reader.start()
        }
    }

    public func send(_ message: Data) throws {
        var line = message
        line.append(0x0A)
        try writeLock.withLock {
            try line.withUnsafeBytes { try writeAll($0) }
        }
    }

    private func writeAll(_ bytes: UnsafeRawBufferPointer) throws {
        guard var cursor = bytes.baseAddress else { return }
        var remaining = bytes.count
        while remaining > 0 {
            let written = Darwin.write(output, cursor, remaining)
            if written < 0 {
                if errno == EINTR { continue }
                throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO)
            }
            cursor += written
            remaining -= written
        }
    }
}

/// Splits a byte stream into lines, reading in large chunks to keep system calls few.
struct LineReader {
    private static let chunkSize = 64 * 1024
    let fileDescriptor: Int32

    func run(yieldingTo continuation: AsyncThrowingStream<Data, any Error>.Continuation) {
        let buffer = UnsafeMutableRawBufferPointer.allocate(byteCount: Self.chunkSize, alignment: 1)
        defer { buffer.deallocate() }
        var pending = Data()

        while true {
            let count = read(fileDescriptor, buffer.baseAddress, Self.chunkSize)
            if count == 0 { break }
            if count < 0 {
                if errno == EINTR { continue }
                continuation.finish(throwing: POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO))
                return
            }
            var lineStart = 0
            for index in 0..<count where buffer[index] == 0x0A {
                pending.append(contentsOf: buffer[lineStart..<index])
                Self.emit(&pending, to: continuation)
                lineStart = index + 1
            }
            pending.append(contentsOf: buffer[lineStart..<count])
        }
        Self.emit(&pending, to: continuation)
        continuation.finish()
    }

    private static func emit(_ line: inout Data, to continuation: AsyncThrowingStream<Data, any Error>.Continuation) {
        if line.last == 0x0D { line.removeLast() }
        if !line.isEmpty { continuation.yield(line) }
        line = Data()
    }
}
