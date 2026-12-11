import Foundation
import Testing

@testable import MCPCore

struct TransportTests {
    @Test func splitsLinesAcrossReadsAndSkipsBlankOnes() async throws {
        let long = String(repeating: "x", count: 100_000)
        let lines = try await read("a\r\n\n{\"x\":1}\n\(long)\npartial")
        #expect(lines == ["a", "{\"x\":1}", long, "partial"])
    }

    @Test func writesOneMessagePerLine() throws {
        let pipe = Pipe()
        let transport = StdioTransport(input: -1, output: pipe.fileHandleForWriting.fileDescriptor)
        try transport.send(Data(#"{"a":1}"#.utf8))
        try transport.send(Data("{}".utf8))
        try pipe.fileHandleForWriting.close()
        let written = String(decoding: pipe.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
        #expect(written == "{\"a\":1}\n{}\n")
    }

    private func read(_ text: String) async throws -> [String] {
        let pipe = Pipe()
        let writer = pipe.fileHandleForWriting
        Thread.detachNewThread {
            writer.write(Data(text.utf8))
            try? writer.close()
        }
        let (stream, continuation) = AsyncThrowingStream<Data, any Error>.makeStream()
        let descriptor = pipe.fileHandleForReading.fileDescriptor
        Thread.detachNewThread {
            LineReader(fileDescriptor: descriptor).run(yieldingTo: continuation)
        }
        var lines: [String] = []
        for try await line in stream {
            lines.append(String(decoding: line, as: UTF8.self))
        }
        return lines
    }
}
