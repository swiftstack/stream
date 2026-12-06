import Testing
@testable import Stream

@Test("BufferedInputStream")
func bufferedInputStream() async throws {
    let baseStream = TestInputStreamSequence()
    let stream = BufferedInputStream(baseStream: baseStream, capacity: 10)
    #expect(stream.allocated == 10)
    #expect(stream.buffered == 0)

    func read(count: Int) async throws -> [UInt8] {
        var buffer = [UInt8](repeating: 0, count: count)
        #expect(try await stream.read(to: &buffer, byteCount: count) == count)
        return buffer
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
    #expect(stream.readPosition == stream.storage)
    #expect(stream.writePosition == stream.storage)
}

@Test("BufferedInputStream default capacity")
func bufferedInputStreamDefaultCapacity() async throws {
    let stream = BufferedInputStream(baseStream: MemoryStream([]))
    #expect(stream.allocated == 256)
    #expect(stream.buffered == 0)
}

@Test("consume(count:) across multiple feeds")
func consumeMultiChunk() async throws {
    let base = OneByteInputStream([1, 2, 3, 4, 5, 6, 7, 8, 9, 10])
    let stream = BufferedInputStream(baseStream: base, capacity: 4)
    try await stream.consume(count: 10)
    #expect(stream.buffered == 0)
}

@Test("consume(count:) keeps overshoot bytes buffered")
func consumeOvershoot() async throws {
    let base = BurstInputStream([1, 2, 3, 4, 5, 6, 7, 8], chunk: 3)
    let stream = BufferedInputStream(baseStream: base, capacity: 4)
    try await stream.consume(count: 5)
    #expect(stream.buffered == 1)
    let bytes = try await stream.read(count: 3)
    #expect(bytes == [6, 7, 8])
}

@Test("cache(count:) with partial feed")
func cachePartialFeed() async throws {
    let base = OneByteInputStream([1, 2, 3, 4, 5])
    let stream = BufferedInputStream(baseStream: base, capacity: 8)
    let cached = try await stream.cache(count: 5)
    #expect(cached)
}

@Test("peek(count:) with partial feed")
func peekPartialFeed() async throws {
    let base = BurstInputStream([1, 2, 3, 4, 5, 6, 7, 8], chunk: 3)
    let stream = BufferedInputStream(baseStream: base, capacity: 4)
    let count = try await stream.peek(count: 5) { $0.count }
    #expect(count == 5)
}

@Test("seek with buffered data")
func seekWithBufferedData() async throws {
    let base = SeekableInputStream([1, 2, 3, 4, 5, 6, 7, 8, 9, 10])
    let stream = BufferedInputStream(baseStream: base, capacity: 8)
    let bytes = try await stream.read(count: 5)
    #expect(bytes == [1, 2, 3, 4, 5])
    try await stream.seek(to: 0, from: .begin)
    let bytes2 = try await stream.read(count: 5)
    #expect(bytes2 == [1, 2, 3, 4, 5])
}

// MARK: - helpers

final class TestInputStreamSequence: InputStream {
    func read(
        to buffer: UnsafeMutableRawPointer,
        byteCount: Int
    ) throws -> Int {
        let buffer = UnsafeMutableRawBufferPointer(
            start: buffer,
            count: byteCount)
        for i in 0..<byteCount {
            buffer[i] = UInt8(truncatingIfNeeded: i)
        }
        return byteCount
    }
}

final class OneByteInputStream: InputStream {
    var bytes: [UInt8]
    init(_ bytes: [UInt8]) { self.bytes = bytes }

    func read(
        to buffer: UnsafeMutableRawPointer,
        byteCount: Int
    ) -> Int {
        let n = min(1, bytes.count)
        buffer.copyMemory(from: bytes, byteCount: n)
        bytes.removeFirst(n)
        return n
    }
}

final class BurstInputStream: InputStream {
    var bytes: [UInt8]
    let chunk: Int
    init(_ bytes: [UInt8], chunk: Int) { self.bytes = bytes; self.chunk = chunk }

    func read(
        to buffer: UnsafeMutableRawPointer,
        byteCount: Int
    ) -> Int {
        let n = min(chunk, bytes.count, byteCount)
        buffer.copyMemory(from: bytes, byteCount: n)
        bytes.removeFirst(n)
        return n
    }
}


final class SeekableInputStream: InputStream, Seekable {
    var bytes: [UInt8]
    var position = 0

    init(_ bytes: [UInt8]) { self.bytes = bytes }

    func read(
        to buffer: UnsafeMutableRawPointer,
        byteCount: Int
    ) -> Int {
        let n = min(byteCount, bytes.count - position)
        bytes.withUnsafeBufferPointer { ptr in
            buffer.copyMemory(from: ptr.baseAddress! + position, byteCount: n)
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
    let stream = BufferedInputStream(baseStream: base, capacity: 4)

    _ = try await stream.read(count: 2)
    #expect(stream.buffered == 2)
    #expect(base.position == 4)

    try await stream.seek(to: 8, from: .current)
    #expect(stream.buffered == 0)
    #expect(base.position == 10)
    #expect(try stream.position == 10)
    #expect(try await stream.read(count: 1) == [10])
}

@Test("seek inside the buffered window")
func seekInsideBuffered() async throws {
    let base = SeekableInputStream([0, 1, 2, 3, 4, 5, 6, 7, 8, 9])
    let stream = BufferedInputStream(baseStream: base, capacity: 8)

    _ = try await stream.read(count: 2)
    #expect(stream.buffered == 6)

    try await stream.seek(to: 3, from: .current)
    #expect(stream.buffered == 3)
    #expect(try stream.position == 5)
    #expect(try await stream.read(count: 1) == [5])
}

@Test("position")
func bufferedInputStreamPosition() async throws {
    let base = SeekableInputStream([0, 1, 2, 3, 4, 5, 6, 7, 8, 9])
    let stream = BufferedInputStream(baseStream: base, capacity: 4)

    #expect(try stream.position == 0)
    _ = try await stream.read(count: 1)
    #expect(stream.buffered == 3)
    #expect(try stream.position == 1)
    _ = try await stream.read(count: 3)
    #expect(stream.buffered == 0)
    #expect(try stream.position == 4)
}
