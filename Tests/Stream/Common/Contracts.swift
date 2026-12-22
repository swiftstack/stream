import Testing
import Stream

private struct BodyError: Error {}

@Test("read(count:body:) keeps the position when body throws")
func readCountThrowingBody() async throws {
    var stream = MemoryStream("abc")
    #expect(throws: BodyError.self) {
        _ = try stream.read(count: 2) { _ -> Int in
            throw BodyError()
        }
    }
    let position = stream.position
    #expect(position == 0)
}

@Test("read(mode:while:body:) keeps the position when body throws")
func readWhileThrowingBody() async throws {
    var stream = MemoryStream("abc")
    #expect(throws: BodyError.self) {
        _ = try stream.read(mode: .untilEnd, while: { _ in true }) { _ -> Int in
            throw BodyError()
        }
    }
    let position = stream.position
    #expect(position == 0)
}

@Test("BufferedInputStream keeps the position when body throws")
func bufferedReadThrowingBody() async throws {
    var stream = BufferedInputStream(baseStream: MemoryStream("abcdef"))
    await #expect(throws: BodyError.self) {
        _ = try await stream.read(count: 2) { _ -> Int in
            throw BodyError()
        }
    }
    let position = try stream.position
    #expect(position == 0)
}

@Test("negative read counts are rejected")
func negativeReadCount() async throws {
    var stream = MemoryStream("abc")
    #expect(throws: StreamError.invalidArgument) {
        _ = try stream.read(count: -1) { $0.count }
    }
}

private struct AlwaysZeroOutput: OutputStream {
    mutating func write(_ buffer: Span<UInt8>) throws -> Int {
        0
    }
}

@Test("flush reports a base stream that makes no progress")
func flushNoProgress() async throws {
    var stream = BufferedOutputStream(
        baseStream: AlwaysZeroOutput(), capacity: 4)
    let bytes: [UInt8] = [1]
    try await stream.writeAll(bytes.span)

    await #expect(throws: StreamError.writeFailed) {
        try await stream.flush()
    }
    #expect(stream.buffered == 1)
}

private final class FlakyOutput: OutputStream {
    struct Failure: Error {}

    var written = [UInt8]()
    var budget: Int

    init(budget: Int) {
        self.budget = budget
    }

    func write(_ buffer: Span<UInt8>) throws -> Int {
        guard budget > 0 else { throw Failure() }
        let count = min(budget, buffer.count)
        for index in 0..<count {
            written.append(buffer[index])
        }
        budget -= count
        return count
    }
}

@Test("flush does not resend bytes after a partial write error")
func flushPartialError() async throws {
    let base = FlakyOutput(budget: 2)
    var stream = BufferedOutputStream(baseStream: base, capacity: 4)
    let bytes: [UInt8] = [1, 2, 3]
    try await stream.writeAll(bytes.span)

    await #expect(throws: FlakyOutput.Failure.self) {
        try await stream.flush()
    }
    #expect(base.written == [1, 2])
    #expect(stream.buffered == 1)

    base.budget = 8
    try await stream.flush()
    #expect(base.written == [1, 2, 3])
    #expect(stream.buffered == 0)
}

private final class DuplexMemoryStream: Stream {
    var written = [UInt8]()
    var input = [UInt8]()

    func read(to buffer: inout MutableSpan<UInt8>) -> Int {
        let count = min(input.count, buffer.count)
        for index in 0..<count {
            buffer[index] = input[index]
        }
        input.removeFirst(count)
        return count
    }

    func write(_ buffer: Span<UInt8>) -> Int {
        for index in 0..<buffer.count {
            written.append(buffer[index])
        }
        return buffer.count
    }
}

@Test("BufferedStream flushes pending output before reading")
func bufferedStreamFlushesBeforeRead() async throws {
    let base = DuplexMemoryStream()
    var stream = BufferedStream(baseStream: base, capacity: 8)
    let bytes: [UInt8] = [1, 2, 3]
    _ = try await stream.write(bytes.span)
    #expect(base.written.isEmpty)

    var buffer = [UInt8](repeating: 0, count: 4)
    var span = buffer.mutableSpan
    _ = try await stream.read(to: &span)
    #expect(base.written == bytes)
}
