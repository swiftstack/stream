import Testing
@testable import Stream

@Test("BufferedInputStream")
func bufferedInputStream() async throws {
    let baseStream = TestInputStreamSequence()
    var stream = BufferedInputStream(baseStream: baseStream, capacity: 10)
    #expect(stream.allocated == 10)
    #expect(stream.buffered == 0)

    func read(count: Int) async throws -> [UInt8] {
        let buffer = UnsafeMutableBufferPointer<UInt8>.allocate(capacity: count)
        defer { buffer.deallocate() }
        var span = MutableSpan(_unsafeElements: buffer)
        #expect(try await stream.read(to: &span) == count)
        return Array(buffer)
    }

    #expect(try await read(count: 5) == [0, 1, 2, 3, 4])
    #expect(stream.buffered == 5)
    #expect(try await read(count: 2) == [5, 6])
    #expect(stream.buffered == 3)
    #expect(try await read(count: 13) == [7, 8, 9, 0, 1, 2, 3, 4, 5, 6, 7, 8, 9])
    #expect(stream.buffered == 0)

    #expect(try await read(count: 10) == [0, 1, 2, 3, 4, 5, 6, 7, 8, 9])
    #expect(stream.buffered == 0)

    #expect(try await read(count: 12) == [0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11])
    #expect(stream.buffered == 0)

    #expect(try await read(count: 9) == [0, 1, 2, 3, 4, 5, 6, 7, 8])
    #expect(stream.buffered == 1)
    #expect(try await read(count: 12) == [9, 0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10])
    #expect(stream.buffered == 0)
    // test if stream resets if drained
    stream.clear()
    #expect(stream.buffered == 0)
    _ = try await read(count: 1)
    #expect(stream.buffered == 9)
    _ = try await read(count: 9)
    #expect(stream.buffered == 0)
    #expect(stream.buffer.readIndex == 0)
    #expect(stream.buffer.writeIndex == 0)
}

@Test("BufferedInputStream default capacity")
func bufferedInputStreamDefaultCapacity() async throws {
    let stream = BufferedInputStream(baseStream: MemoryStream(copying: Span()))
    #expect(stream.allocated == 256)
    #expect(stream.buffered == 0)
}

@Test("consume(count:) across multiple feeds")
func consumeMultiChunk() async throws {
    let base = OneByteInputStream([1, 2, 3, 4, 5, 6, 7, 8, 9, 10])
    var stream = BufferedInputStream(baseStream: base, capacity: 4)
    try await stream.consume(count: 10)
    #expect(stream.buffered == 0)
}

@Test("consume(count:) keeps overshoot bytes buffered")
func consumeOvershoot() async throws {
    let base = BurstInputStream([1, 2, 3, 4, 5, 6, 7, 8], chunk: 3)
    var stream = BufferedInputStream(baseStream: base, capacity: 4)
    try await stream.consume(count: 5)
    #expect(stream.buffered == 1)
    let bytes = try await stream.read(count: 3)
    #expect(bytes.array == [6, 7, 8])
}

@Test("consume(count:) does not allocate for a huge count")
func consumeHugeCount() async throws {
    let base = OneByteInputStream([1, 2, 3])
    var stream = BufferedInputStream(baseStream: base, capacity: 4)

    await #expect(throws: StreamError.insufficientData) {
        try await stream.consume(count: Int.max)
    }
    #expect(stream.allocated == 4)
    #expect(stream.buffered == 0)
}

@Test("consume(count:) preserves buffered data when base read throws")
func consumePreservesBufferedOnError() async throws {
    let base = FailOnceChunkedInputStream(
        [1, 2, 3, 4], chunk: 2, failOnCall: 2)
    var stream = BufferedInputStream(baseStream: base, capacity: 4)

    let first = try await stream.read(count: 1)
    #expect(first.array == [1])
    #expect(stream.buffered == 1)

    await #expect(throws: TestBufferedReadError.self) {
        try await stream.consume(count: 3)
    }
    #expect(stream.buffered == 1)

    let rest = try await stream.read(count: 3)
    #expect(rest.array == [2, 3, 4])
}

@Test("cache(count:) with partial feed")
func cachePartialFeed() async throws {
    let base = OneByteInputStream([1, 2, 3, 4, 5])
    var stream = BufferedInputStream(baseStream: base, capacity: 8)
    let cached = try await stream.cache(count: 5)
    #expect(cached)
}

@Test("peek(count:) with partial feed")
func peekPartialFeed() async throws {
    let base = BurstInputStream([1, 2, 3, 4, 5, 6, 7, 8], chunk: 3)
    var stream = BufferedInputStream(baseStream: base, capacity: 4)
    let count = try await stream.peek(count: 5) { $0.count }
    #expect(count == 5)
}

@Test("seek with buffered data")
func seekWithBufferedData() async throws {
    let base = SeekableInputStream([1, 2, 3, 4, 5, 6, 7, 8, 9, 10])
    var stream = BufferedInputStream(baseStream: base, capacity: 8)
    let bytes = try await stream.read(count: 5)
    #expect(bytes.array == [1, 2, 3, 4, 5])
    try await stream.seek(to: 0, from: .begin)
    let bytes2 = try await stream.read(count: 5)
    #expect(bytes2.array == [1, 2, 3, 4, 5])
}

private struct TestBufferedReadError: Error {}

private final class FailOnceChunkedInputStream: InputStream {
    var bytes: [UInt8]
    let chunk: Int
    private let failOnCall: Int
    private var calls = 0

    init(_ bytes: [UInt8], chunk: Int, failOnCall: Int) {
        self.bytes = bytes
        self.chunk = chunk
        self.failOnCall = failOnCall
    }

    func read(to buffer: inout MutableSpan<UInt8>) throws -> Int {
        calls += 1
        if calls == failOnCall {
            throw TestBufferedReadError()
        }
        let count = min(chunk, bytes.count, buffer.count)
        for index in 0..<count {
            buffer[index] = bytes[index]
        }
        bytes.removeFirst(count)
        return count
    }
}

@Test("read preserves buffered data when base read throws")
func readPreservesBufferedOnBufferedError() async throws {
    let base = FailOnceChunkedInputStream(
        [1, 2, 3, 4], chunk: 2, failOnCall: 2)
    var stream = BufferedInputStream(baseStream: base, capacity: 4)

    let first = try await stream.read(count: 1)
    #expect(first.array == [1])
    #expect(stream.buffered == 1)

    let storage = UnsafeMutableBufferPointer<UInt8>.allocate(capacity: 3)
    defer { storage.deallocate() }
    var span = MutableSpan(_unsafeElements: storage)

    await #expect(throws: TestBufferedReadError.self) {
        _ = try await stream.read(to: &span)
    }
    #expect(stream.buffered == 1)

    let count = try await stream.read(to: &span)
    #expect(count == 3)
    #expect(Array(storage.prefix(3)) == [2, 3, 4])
}

@Test("read preserves buffered data when direct base read throws")
func readPreservesBufferedOnDirectError() async throws {
    let base = FailOnceChunkedInputStream(
        [1, 2, 3, 4], chunk: 2, failOnCall: 2)
    var stream = BufferedInputStream(baseStream: base, capacity: 4)

    let first = try await stream.read(count: 1)
    #expect(first.array == [1])
    #expect(stream.buffered == 1)

    let storage = UnsafeMutableBufferPointer<UInt8>.allocate(capacity: 5)
    defer { storage.deallocate() }
    var span = MutableSpan(_unsafeElements: storage)

    await #expect(throws: TestBufferedReadError.self) {
        _ = try await stream.read(to: &span)
    }
    #expect(stream.buffered == 1)

    let count = try await stream.read(to: &span)
    #expect(count == 3)
    #expect(Array(storage.prefix(3)) == [2, 3, 4])
}

// MARK: - helpers

final class TestInputStreamSequence: InputStream {
    func read(
        to buffer: inout MutableSpan<UInt8>
    ) throws -> Int {
        for i in 0..<buffer.count {
            buffer[i] = UInt8(truncatingIfNeeded: i)
        }
        return buffer.count
    }
}

final class OneByteInputStream: InputStream {
    var bytes: [UInt8]
    init(_ bytes: [UInt8]) { self.bytes = bytes }

    func read(
        to buffer: inout MutableSpan<UInt8>
    ) -> Int {
        let n = min(1, bytes.count, buffer.count)
        for i in 0..<n {
            buffer[i] = bytes[i]
        }
        bytes.removeFirst(n)
        return n
    }
}

final class BurstInputStream: InputStream {
    var bytes: [UInt8]
    let chunk: Int
    init(_ bytes: [UInt8], chunk: Int) { self.bytes = bytes; self.chunk = chunk }

    func read(
        to buffer: inout MutableSpan<UInt8>
    ) -> Int {
        let n = min(chunk, bytes.count, buffer.count)
        for i in 0..<n {
            buffer[i] = bytes[i]
        }
        bytes.removeFirst(n)
        return n
    }
}


final class SeekableInputStream: InputStream, Seekable {
    var bytes: [UInt8]
    var position = 0

    init(_ bytes: [UInt8]) { self.bytes = bytes }

    func read(
        to buffer: inout MutableSpan<UInt8>
    ) -> Int {
        let n = min(buffer.count, bytes.count - position)
        for i in 0..<n {
            buffer[i] = bytes[position + i]
        }
        position += n
        return n
    }

    func seek(to offset: Int, from origin: SeekOrigin) async throws {
        switch origin {
        case .begin: position = offset
        case .current: position += offset
        case .end: position = bytes.count + offset
        }
    }
}

@Test("seek forward past the buffered window")
func seekForwardPastBuffered() async throws {
    let base = SeekableInputStream(Array(0..<16))
    var stream = BufferedInputStream(baseStream: base, capacity: 4)

    _ = try await stream.read(count: 2)
    #expect(stream.buffered == 2)
    #expect(stream.baseStream.position == 4)

    try await stream.seek(to: 8, from: .current)
    #expect(stream.buffered == 0)
    #expect(stream.baseStream.position == 10)
    #expect(try stream.position == 10)
    let byte10 = try await stream.read(count: 1)
    #expect(byte10.array == [10])
}

@Test("seek backward relative to the buffered stream")
func seekBackwardWithBufferedData() async throws {
    let base = SeekableInputStream(Array(0..<10))
    var stream = BufferedInputStream(baseStream: base, capacity: 4)

    _ = try await stream.read(count: 1)
    #expect(stream.baseStream.position == 4)
    #expect(stream.buffered == 3)

    try await stream.seek(to: -1, from: .current)
    #expect(stream.baseStream.position == 0)
    #expect(stream.buffered == 0)
    #expect(try stream.position == 0)

    let bytes = try await stream.read(count: 1)
    #expect(bytes.array == [0])
}

@Test("seek backward overflow leaves the buffer intact")
func seekBackwardOverflow() async throws {
    let base = SeekableInputStream(Array(0..<10))
    var stream = BufferedInputStream(baseStream: base, capacity: 4)

    _ = try await stream.read(count: 1)
    await #expect(throws: StreamError.invalidSeekOffset) {
        try await stream.seek(to: Int.min, from: .current)
    }
    #expect(stream.baseStream.position == 4)
    #expect(stream.buffered == 3)
    #expect(try stream.position == 1)
}

@Test("seek inside the buffered window")
func seekInsideBuffered() async throws {
    let base = SeekableInputStream([0, 1, 2, 3, 4, 5, 6, 7, 8, 9])
    var stream = BufferedInputStream(baseStream: base, capacity: 8)

    _ = try await stream.read(count: 2)
    #expect(stream.buffered == 6)

    try await stream.seek(to: 3, from: .current)
    #expect(stream.buffered == 3)
    #expect(try stream.position == 5)
    let byte5 = try await stream.read(count: 1)
    #expect(byte5.array == [5])
}

@Test("position")
func bufferedInputStreamPosition() async throws {
    let base = SeekableInputStream([0, 1, 2, 3, 4, 5, 6, 7, 8, 9])
    var stream = BufferedInputStream(baseStream: base, capacity: 4)

    #expect(try stream.position == 0)
    _ = try await stream.read(count: 1)
    #expect(stream.buffered == 3)
    #expect(try stream.position == 1)
    _ = try await stream.read(count: 3)
    #expect(stream.buffered == 0)
    #expect(try stream.position == 4)
}
