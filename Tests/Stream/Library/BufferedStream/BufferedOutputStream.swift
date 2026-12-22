import Testing
@testable import Stream

@Test("BufferedOutputStream")
func bufferedOutputStream() async throws {
    let byteStream = TestStream()
    var stream = BufferedOutputStream(baseStream: byteStream, capacity: 10)
    #expect(stream.allocated == 10)
    #expect(stream.buffered == 0)

    #expect(try await stream.write([0, 1, 2, 3, 4], byteCount: 5) == 5)
    #expect(stream.buffered == 5)
    #expect(try await stream.write([5, 6], byteCount: 2) == 2)
    #expect(stream.buffered == 7)
    #expect(try await stream.write([7, 8, 9], byteCount: 3) == 3)
    #expect(stream.buffered == 0)

    #expect(stream.baseStream.bytes == [0, 1, 2, 3, 4, 5, 6, 7, 8, 9])
    stream.baseStream.bytes = []

    #expect(
        try await stream.write(
            [0, 1, 2, 3, 4, 5, 6, 7, 8],
            byteCount: 9
        ) == 9
    )
    #expect(stream.buffered == 9)
    #expect(
        try await stream.write(
            [9, 0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11],
            byteCount: 13
        )
        ==
        13
    )
    #expect(stream.buffered == 0)

    #expect(stream.baseStream.bytes == [
        0, 1, 2, 3, 4, 5, 6, 7, 8,
        9, 0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11
    ])
    stream.baseStream.bytes = []

    #expect(
        try await stream.write(
            [0, 1, 2, 3, 4, 5, 6, 7, 8],
            byteCount: 9
        ) == 9
    )
    #expect(stream.buffered == 9)
    #expect(try await stream.write([9, 0, 1], byteCount: 3) == 3)
    #expect(stream.buffered == 2)

    #expect(stream.baseStream.bytes == [0, 1, 2, 3, 4, 5, 6, 7, 8, 9])
    stream.baseStream.bytes = []

    #expect(try await stream.flush() == ())
    #expect(stream.buffered == 0)

    #expect(stream.baseStream.bytes == [0, 1])
}

@Test("BufferedOutputStream default capacity")
func bufferedOutputStreamDefaultCapacity() async throws {
    let stream = BufferedOutputStream(baseStream: MemoryStream())
    #expect(stream.allocated == 256)
    #expect(stream.buffered == 0)
}


@Test("output stream partial write")
func outputPartialWrite() async throws {
    let base = PartialOutputStream(maxWrite: 3)
    var stream = BufferedOutputStream(baseStream: base, capacity: 8)
    try await stream.writeAll([UInt8](repeating: 1, count: 20).span)
    try await stream.flush()
    #expect(stream.baseStream.bytes.count == 20)
}

@Test("flush with zero-byte base write")
func flushZeroWrite() async throws {
    let base = ZeroOutputStream()
    var stream = BufferedOutputStream(baseStream: base, capacity: 8)
    try await stream.writeAll([UInt8](repeating: 1, count: 4).span)
    // must not hang; should throw or complete
    await #expect(throws: StreamError.writeFailed) {
        try await stream.flush()
    }
}

private struct TestFlushError: Error {}

private final class FailOncePartialOutputStream: OutputStream {
    var bytes: [UInt8] = []
    let firstWriteCount: Int
    private var calls = 0

    init(firstWriteCount: Int) {
        self.firstWriteCount = firstWriteCount
    }

    func write(_ buffer: Span<UInt8>) throws -> Int {
        calls += 1
        if calls == 1 {
            let count = min(firstWriteCount, buffer.count)
            for index in 0..<count {
                bytes.append(buffer[index])
            }
            return count
        }
        if calls == 2 {
            throw TestFlushError()
        }
        for index in 0..<buffer.count {
            bytes.append(buffer[index])
        }
        return buffer.count
    }
}

@Test("flush keeps unsent bytes after a partial write error")
func flushPartialWriteError() async throws {
    let base = FailOncePartialOutputStream(firstWriteCount: 2)
    var stream = BufferedOutputStream(baseStream: base, capacity: 8)

    try await stream.writeAll([1, 2, 3, 4].span)
    await #expect(throws: TestFlushError.self) {
        try await stream.flush()
    }
    #expect(stream.buffered == 2)
    #expect(base.bytes == [1, 2])

    try await stream.flush()
    #expect(stream.buffered == 0)
    #expect(base.bytes == [1, 2, 3, 4])
}

@Test("writeAll reports a zero-byte base write")
func writeAllZeroWrite() async throws {
    let base = ZeroOutputStream()
    var stream = BufferedOutputStream(baseStream: base, capacity: 8)

    await #expect(throws: StreamError.writeFailed) {
        try await stream.writeAll(
            [UInt8](repeating: 1, count: 16).span)
    }
    #expect(stream.buffered == 0)
}

// MARK: - helpers

final class PartialOutputStream: OutputStream {
    var bytes: [UInt8] = []
    let maxWrite: Int

    init(maxWrite: Int) {
        self.maxWrite = maxWrite
    }

    func write(
        _ buffer: Span<UInt8>
    ) -> Int {
        let n = min(maxWrite, buffer.count)
        for i in 0..<n {
            bytes.append(buffer[i])
        }
        return n
    }
}

final class ZeroOutputStream: OutputStream {
    func write(
        _ buffer: Span<UInt8>
    ) -> Int {
        0
    }
}

@Test("BufferedOutputStream position accounts for buffered bytes")
func bufferedOutputStreamPosition() async throws {
    let base = MemoryStream()
    var stream = BufferedOutputStream(baseStream: base, capacity: 8)

    #expect(try stream.position == 0)
    try await stream.writeAll([1, 2, 3].span)
    #expect(stream.baseStream.position == 0)
    #expect(try stream.position == 3)

    try await stream.flush()
    #expect(try stream.position == 3)
}

@Test("BufferedOutputStream seek flushes before moving")
func bufferedOutputStreamSeekFlushes() async throws {
    let base = MemoryStream()
    var stream = BufferedOutputStream(baseStream: base, capacity: 8)

    try await stream.writeAll([1, 2, 3].span)
    try await stream.seek(to: 0, from: .begin)

    #expect(stream.buffered == 0)
    #expect(stream.baseStream.position == 0)
    let read = try await stream.baseStream.read(count: 3)
    #expect(read.array == [1, 2, 3])
}

@Test("BufferedOutputStream writes integers across buffer boundaries")
func bufferedOutputStreamIntegerWrites() async throws {
    let values: [(UInt64, Int)] = [
        (UInt64(UInt8.max), 1),
        (UInt64(UInt16.max), 2),
        (UInt64(UInt32.max), 4),
        (UInt64.max, 8),
    ]
    for capacity in [1, 2, 3, 4, 8, 16] {
        var expected: [UInt8] = []
        for (value, size) in values {
            for offset in 0..<size {
                let shift = (size - 1 - offset) * 8
                expected.append(UInt8(truncatingIfNeeded: value >> shift))
            }
        }

        let base = TestStream()
        var stream = BufferedOutputStream(baseStream: base, capacity: capacity)
        for (value, size) in values {
            switch size {
            case 1: try await stream.write(UInt8(truncatingIfNeeded: value))
            case 2: try await stream.write(UInt16(truncatingIfNeeded: value))
            case 4: try await stream.write(UInt32(truncatingIfNeeded: value))
            default: try await stream.write(value)
            }
        }
        try await stream.flush()
        #expect(stream.baseStream.bytes == expected)
    }
}
