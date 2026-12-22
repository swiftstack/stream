import Testing
@testable import Stream

private class TestStreamWithLimit: InputStream {
    var limit: Int?
    var counter: UInt8 = 0

    init(byteLimit limit: Int? = nil) {
        self.limit = limit
    }

    func read(
        to buffer: inout MutableSpan<UInt8>
    ) throws -> Int {
        var byteCount = buffer.count
        if let limit = limit {
            byteCount = min(limit, byteCount)
            self.limit = limit - byteCount
        }
        counter = counter &+ 1
        for i in 0..<byteCount {
            buffer[i] = counter
        }
        return byteCount
    }
}

@Test("BufferedInputStream+StreamReader read")
func bufferedInputStreamReaderRead() async throws {
    var stream = BufferedInputStream(
        baseStream: TestStreamWithLimit(),
        capacity: 1)
    #expect(stream.buffer.expandable == true)
    #expect(stream.allocated == 1)

    var buffer = try await stream.read(count: 10)
    #expect(buffer.array == [UInt8](repeating: 1, count: 10))
    #expect(stream.buffer.readIndex == 10)
    // allocated(1) < requested,
    // so we reserve requested(10) * 2
    #expect(stream.buffer.writeIndex == 20)

    // still have buffered data
    buffer = try await stream.read(count: 10)
    #expect(buffer.array == [UInt8](repeating: 1, count: 10))
    #expect(stream.buffer.readIndex == 0)
    #expect(stream.buffer.writeIndex == 0)

    // buffer is empty so another read
    // from the source stream initiated
    buffer = try await stream.read(count: 5)
    #expect(buffer.array == [UInt8](repeating: 2, count: 5))
    #expect(stream.buffer.readIndex == 5)
    #expect(stream.buffer.writeIndex == 20)

    // stil have 15 bytes
    // reallocate x2 because the content is > capacity / 2
    buffer = try await stream.read(count: 20)
    #expect(
        buffer.array
        ==
        [UInt8](repeating: 2, count: 15)
        +
        [UInt8](repeating: 3, count: 5))
    #expect(stream.buffer.readIndex == 20)
    #expect(stream.buffer.writeIndex == 40)

    buffer = try await stream.read(count: 10)
    #expect(buffer.array == [UInt8](repeating: 3, count: 10))
    #expect(stream.buffer.readIndex == 30)
    #expect(stream.buffer.writeIndex == 40)
    #expect(stream.allocated == 40)

    // shift << the content because it's < capacity / 2
    buffer = try await stream.read(count: 20)
    #expect(
        buffer.array
        ==
        [UInt8](repeating: 3, count: 10)
        +
        [UInt8](repeating: 4, count: 10))
    #expect(stream.buffer.readIndex == 20)
    #expect(stream.buffer.writeIndex == 40)
    #expect(stream.allocated == 40)
}

@Test("BufferedInputStream+StreamReader read reserving capacity")
func bufferedInputStreamReaderReadReservingCapacity() async throws {
    var stream = BufferedInputStream(
        baseStream: TestStreamWithLimit(),
        capacity: 10)
    #expect(stream.buffer.expandable == true)
    #expect(stream.allocated == 10)

    var buffer = try await stream.read(count: 10)
    #expect(buffer.array == [UInt8](repeating: 1, count: 10))
    #expect(stream.buffer.readIndex == 0)
    #expect(stream.buffer.writeIndex == 0)

    buffer = try await stream.read(count: 10)
    #expect(buffer.array == [UInt8](repeating: 2, count: 10))
    #expect(stream.buffer.readIndex == 0)
    #expect(stream.buffer.writeIndex == 0)
}

@Test("BufferedInputStream+StreamReader read fixed capacity")
func bufferedInputStreamReaderReadFixedCapacity() async throws {
    var stream = BufferedInputStream(
        baseStream: TestStreamWithLimit(),
        capacity: 10,
        expandable: false)
    #expect(stream.buffer.expandable == false)
    #expect(stream.allocated == 10)

    var buffer = try await stream.read(count: 10)
    #expect(buffer.array == [UInt8](repeating: 1, count: 10))
    #expect(stream.buffer.readIndex == 0)
    #expect(stream.buffer.writeIndex == 0)

    await #expect(throws: StreamError.notEnoughSpace) {
        _ = try await stream.read(count: 11)
    }

    #expect(stream.buffer.readIndex == 0)
    #expect(stream.buffer.writeIndex == 0)

    buffer = try await stream.read(count: 2)
    #expect(buffer.array == [UInt8](repeating: 2, count: 2))
    #expect(stream.buffer.readIndex == 2)
    #expect(stream.buffer.writeIndex == 10)

    // shift the rest and fill with another read
    buffer = try await stream.read(count: 9)
    #expect(buffer.array == [UInt8](repeating: 2, count: 8) + [3])
    #expect(stream.buffer.readIndex == 9)
    #expect(stream.buffer.writeIndex == 10)
}

private struct TestBodyError: Error {}

@Test("BufferedInputStream+StreamReader rejects negative counts")
func bufferedInputStreamReaderNegativeCounts() async throws {
    var stream = BufferedInputStream(
        baseStream: MemoryStream("Hello"),
        capacity: 4)

    await #expect(throws: StreamError.invalidArgument) {
        _ = try await stream.cache(count: -1)
    }
    await #expect(throws: StreamError.invalidArgument) {
        _ = try await stream.peek(count: -1) { $0.count }
    }
    await #expect(throws: StreamError.invalidArgument) {
        _ = try await stream.read(count: -1)
    }
    await #expect(throws: StreamError.invalidArgument) {
        try await stream.consume(count: -1)
    }
    #expect(stream.buffered == 0)
}

@Test("BufferedInputStream+StreamReader rejects huge read counts")
func bufferedInputStreamReaderHugeCount() async throws {
    var stream = BufferedInputStream(
        baseStream: MemoryStream("Hello"),
        capacity: 4)

    await #expect(throws: StreamError.notEnoughSpace) {
        _ = try await stream.read(count: Int.max)
    }
}

@Test("BufferedInputStream+StreamReader does not consume when read body throws")
func bufferedInputStreamReaderThrowingBodyDoesNotConsume() async throws {
    let bytes: [UInt8] = [1, 2, 3, 4]
    var stream = BufferedInputStream(
        baseStream: MemoryStream(copying: bytes.span),
        capacity: 4)

    await #expect(throws: TestBodyError.self) {
        _ = try await stream.read(count: 2) { _ in
            throw TestBodyError()
        }
    }
    #expect(stream.buffered == 4)

    await #expect(throws: TestBodyError.self) {
        _ = try await stream.read(while: { $0 != 3 }) { _ in
            throw TestBodyError()
        }
    }
    #expect(stream.buffered == 4)

    let result = try await stream.read(count: 2)
    #expect(result.array == [1, 2])
}

@Test("BufferedInputStream+StreamReader reads negative signed integers")
func bufferedInputStreamReaderReadSignedInteger() async throws {
    let bytes: [UInt8] = [
        0xFF,
        0xFF, 0xFE,
        0xFF, 0xFF, 0xFF, 0xFE,
        0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFE,
    ]
    var stream = BufferedInputStream(
        baseStream: MemoryStream(copying: bytes.span),
        capacity: 4)

    #expect(try await stream.read(Int8.self) == -1)
    #expect(try await stream.read(Int16.self) == -2)
    #expect(try await stream.read(Int32.self) == -2)
    #expect(try await stream.read(Int64.self) == -2)
}

@Test("BufferedInputStream+StreamReader read byte")
func bufferedInputStreamReaderReadByte() async throws {
    var stream = BufferedInputStream(
        baseStream: TestStreamWithLimit(byteLimit: 4),
        capacity: 2)

    #expect(try await stream.read(UInt8.self) == 1)
    #expect(try await stream.read(UInt8.self) == 1)
    #expect(try await stream.read(UInt8.self) == 2)
    #expect(try await stream.read(UInt8.self) == 2)

    await #expect(throws: StreamError.insufficientData) {
        try await stream.read(UInt8.self)
    }
}

@Test("BufferedInputStream+StreamReader read while")
func bufferedInputStreamReaderReadWhile() async throws {
    var stream = BufferedInputStream(
        baseStream: TestStreamWithLimit(),
        capacity: 5)
    #expect(stream.buffer.expandable == true)
    #expect(stream.allocated == 5)

    let buffer = try await stream.read(while: { $0 != 3 })
    #expect(
        buffer.array
        ==
        [UInt8](repeating: 1, count: 5)
        +
        [UInt8](repeating: 2, count: 7))
    #expect(stream.buffer.readIndex == 12)
    #expect(stream.buffer.writeIndex == 26)
}

@Test("BufferedInputStream+StreamReader read until end")
func bufferedInputStreamReaderReadUntilEnd() async throws {
    var stream = BufferedInputStream(
        baseStream: TestStreamWithLimit(byteLimit: 5),
        capacity: 5)

    await #expect(throws: StreamError.insufficientData) {
        _ = try await stream.read(mode: .strict, while: { $0 == 1 })
    }
    // NOTE: does not consume bytes on error
    #expect(stream.buffered == 5)

    _ = try await stream.read(mode: .untilEnd, while: { $0 == 1 })
}

@Test("BufferedInputStream+StreamReader read until")
func bufferedInputStreamReaderReadUntil() async throws {
    var stream = BufferedInputStream(
        baseStream: TestStreamWithLimit(),
        capacity: 5)
    #expect(stream.buffer.expandable == true)
    #expect(stream.allocated == 5)

    try await stream.read(until: 3) { buffer in
        let expected =
            [UInt8](repeating: 1, count: 5)
            +
            [UInt8](repeating: 2, count: 7)
        #expect(buffer.copiedArray() == expected)
    }
    #expect(stream.buffer.readIndex == 12)
    #expect(stream.buffer.writeIndex == 26)
}

@Test("BufferedInputStream+StreamReader peek")
func bufferedInputStreamReaderPeek() async throws {
    var stream = BufferedInputStream(
        baseStream: TestStreamWithLimit(byteLimit: 10),
        capacity: 10,
        expandable: false)
    #expect(try await stream.feed() == true)
    #expect(stream.buffer.readIndex == 0)
    #expect(stream.buffer.writeIndex == 10)

    await #expect(throws: StreamError.notEnoughSpace) {
        try await stream.cache(count: 15)
    }

    #expect(try await stream.cache(count: 5) == true)
    #expect(try await stream.next(is: [UInt8](repeating: 1, count: 5)))
    #expect(stream.buffer.readIndex == 0)
    #expect(stream.buffer.writeIndex == 10)

    #expect(try await stream.read(count: 10).count == 10)
    #expect(try await stream.cache(count: 5) == false)
}

@Test("BufferedInputStream+StreamReader consume")
func bufferedInputStreamReaderConsume() async throws {
    var stream = BufferedInputStream(
        baseStream: TestStreamWithLimit(),
        capacity: 10)
    #expect(stream.buffer.readIndex == 0)
    #expect(stream.buffer.writeIndex == 0)

    try await stream.consume(count: 5)

    #expect(stream.buffer.readIndex == 5)
    #expect(stream.buffer.writeIndex == 10)

    try await stream.consume(count: 5)

    #expect(stream.buffer.readIndex == 0)
    #expect(stream.buffer.writeIndex == 0)

    let buffer = try await stream.read(count: 5)
    #expect(buffer.array == [UInt8](repeating: 2, count: 5))
    #expect(stream.buffer.readIndex == 5)
    #expect(stream.buffer.writeIndex == 10)
}

@Test("BufferedInputStream+StreamReader consume not expandable")
func bufferedInputStreamReaderConsumeNotExpandable() async throws {
    var stream = BufferedInputStream(
        baseStream: TestStreamWithLimit(),
        capacity: 10,
        expandable: false)
    #expect(stream.buffer.readIndex == 0)
    #expect(stream.buffer.writeIndex == 0)
    #expect(stream.buffer.expandable == false)
    #expect(stream.allocated == 10)

    try await stream.consume(count: 15)

    #expect(stream.buffer.readIndex == 5)
    #expect(stream.buffer.writeIndex == 10)
    #expect(stream.buffer.expandable == false)
    #expect(stream.allocated == 10)

    let buffer = try await stream.read(count: 5)
    #expect(buffer.array == [UInt8](repeating: 2, count: 5))
    #expect(stream.buffer.readIndex == 0)
    #expect(stream.buffer.writeIndex == 0)
}

@Test("BufferedInputStream+StreamReader consume byte")
func bufferedInputStreamReaderConsumeByte() async throws {
    var stream = BufferedInputStream(
        baseStream: TestStreamWithLimit(byteLimit: 2))
    #expect(stream.buffered == 0)

    #expect(try await stream.consume(UInt8(1)) == true)
    #expect(stream.buffered == 1)

    #expect(try await stream.consume(UInt8(2)) == false)
    #expect(stream.buffered == 1)

    #expect(try await stream.consume(UInt8(1)) == true)
    #expect(stream.buffered == 0)

    await #expect(throws: StreamError.insufficientData) {
        try await stream.consume(1)
    }
}

@Test("BufferedInputStream+StreamReader consume while")
func bufferedInputStreamReaderConsumeWhile() async throws {
    try await checkConsume { try await $0.consume(while: { $0 == 1 || $0 == 2 }) }
}

@Test("BufferedInputStream+StreamReader consume until")
func bufferedInputStreamReaderConsumeUntil() async throws {
    try await checkConsume { try await $0.consume(until: 3) }
}

@Test("BufferedInputStream+StreamReader consume empty")
func bufferedInputStreamReaderConsumeEmpty() async throws {
    var stream = BufferedInputStream(baseStream: MemoryStream(copying: Span()))
    await #expect(throws: StreamError.insufficientData) {
        try await stream.consume(count: 1)
    }
}

@Test("BufferedInputStream+StreamReader feed less than read count")
func bufferedInputStreamReaderFeedLessThanReadCount() async throws {
    var stream = BufferedInputStream(
        baseStream: TestStreamWithLimit(byteLimit: 20),
        capacity: 10)
    #expect(stream.buffer.readIndex == 0)
    #expect(stream.buffer.writeIndex == 0)

    let buffer = try await stream.read(count: 20)
    #expect(buffer.array == [UInt8](repeating: 1, count: 20))
}

@Test("BufferedInputStream+StreamReader clears the buffer after readUntilEnd")
func bufferedInputStreamReaderReadUntilEndClearsBuffer() async throws {
    var stream = BufferedInputStream(
        baseStream: MemoryStream(copying: [0, 1, 2, 3, 4, 5, 6, 7, 8, 9].span))
    let count = try await stream.readUntilEnd { $0.count }
    #expect(count == 10)
    #expect(stream.buffer.readIndex == stream.buffer.writeIndex)
}

@Test("BufferedInputStream+StreamReader readLine()")
func bufferedInputStreamReaderReadLine() async throws {
    var stream = BufferedInputStream(
        baseStream: MemoryStream("line1\r\nline2\n"))
    let line1 = try await stream.readLine()
    let line2 = try await stream.readLine()
    expectLine(line1, "line1")
    expectLine(line2, "line2")
}

@Test("BufferedInputStream+StreamReader readLine() without trailing newline")
func bufferedInputStreamReaderReadLineNoTerminator() async throws {
    var stream = BufferedInputStream(baseStream: MemoryStream("line"))
    let line = try await stream.readLine()
    let end = try await stream.readLine()
    expectLine(line, "line")
    expectLine(end, nil)
}

private struct TestReadError: Error {}

private final class ErrorAfterBytes: InputStream {
    var bytes: [UInt8]

    init(_ bytes: [UInt8]) {
        self.bytes = bytes
    }

    func read(to buffer: inout MutableSpan<UInt8>) throws -> Int {
        guard !bytes.isEmpty else {
            throw TestReadError()
        }
        let count = min(bytes.count, buffer.count)
        for index in 0..<count {
            buffer[index] = bytes[index]
        }
        bytes.removeFirst(count)
        return count
    }
}

@Test("readLine propagates errors after CR")
func bufferedInputStreamReaderReadLineErrorAfterCR() async throws {
    var stream = BufferedInputStream(
        baseStream: ErrorAfterBytes([UInt8]("line\r".utf8)),
        capacity: 16)

    await #expect(throws: TestReadError.self) {
        _ = try await stream.readLine()
    }
}

@Test("readLine returns a line ending with CR at end of stream")
func bufferedInputStreamReaderReadLineTrailingCR() async throws {
    var stream = BufferedInputStream(
        baseStream: MemoryStream("line\r"),
        capacity: 16)

    let line = try await stream.readLine()
    expectLine(line, "line")
    let end = try await stream.readLine()
    expectLine(end, nil)
}

private func checkConsume(
    _ consume: (inout BufferedInputStream<TestStreamWithLimit>) async throws -> Void
) async throws {
    var stream = BufferedInputStream(
        baseStream: TestStreamWithLimit(),
        capacity: 2)

    try await consume(&stream)

    #expect(stream.buffer.readIndex == 0)
    #expect(stream.buffer.writeIndex == 2)
    #expect(stream.buffered == 2)

    let buffer = try await stream.read(count: 10)
    #expect(stream.allocated == 24)
    #expect(stream.buffered == 14)
    #expect(
        buffer.array
        ==
        [UInt8](repeating: 3, count: 2)
        +
        [UInt8](repeating: 4, count: 8))
    #expect(stream.buffer.readIndex == 10)
    #expect(stream.buffer.writeIndex == 24)
}
