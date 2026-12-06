import Testing
@testable import Stream

@Test("BufferedOutputStream")
func bufferedOutputStream() async throws {
    let byteStream = TestStream()
    let stream = BufferedOutputStream(baseStream: byteStream, capacity: 10)
    #expect(stream.allocated == 10)
    #expect(stream.buffered == 0)

    #expect(try await stream.write(from: [0, 1, 2, 3, 4], byteCount: 5) == 5)
    #expect(stream.buffered == 5)
    #expect(try await stream.write(from: [5, 6], byteCount: 2) == 2)
    #expect(stream.buffered == 7)
    #expect(try await stream.write(from: [7, 8, 9], byteCount: 3) == 3)
    #expect(stream.buffered == 0)

    #expect(byteStream.bytes == [0, 1, 2, 3, 4, 5, 6, 7, 8, 9])
    byteStream.bytes = []

    #expect(
        try await stream.write(
            from: [0, 1, 2, 3, 4, 5, 6, 7, 8],
            byteCount: 9
        ) == 9
    )
    #expect(stream.buffered == 9)
    #expect(
        try await stream.write(
            from: [9, 0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11],
            byteCount: 13
        )
        ==
        13
    )
    #expect(stream.buffered == 0)

    #expect(byteStream.bytes == [
        0, 1, 2, 3, 4, 5, 6, 7, 8,
        9, 0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11
    ])
    byteStream.bytes = []

    #expect(
        try await stream.write(
            from: [0, 1, 2, 3, 4, 5, 6, 7, 8],
            byteCount: 9
        ) == 9
    )
    #expect(stream.buffered == 9)
    #expect(try await stream.write(from: [9, 0, 1], byteCount: 3) == 3)
    #expect(stream.buffered == 2)

    #expect(byteStream.bytes == [0, 1, 2, 3, 4, 5, 6, 7, 8, 9])
    byteStream.bytes = []

    #expect(try await stream.flush() == ())
    #expect(stream.buffered == 0)

    #expect(byteStream.bytes == [0, 1])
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
    let stream = BufferedOutputStream(baseStream: base, capacity: 8)
    try await stream.write([UInt8](repeating: 1, count: 20))
    try await stream.flush()
    #expect(base.bytes.count == 20)
}

@Test("flush with zero-byte base write")
func flushZeroWrite() async throws {
    let base = ZeroOutputStream()
    let stream = BufferedOutputStream(baseStream: base, capacity: 8)
    try await stream.write([UInt8](repeating: 1, count: 4))
    // must not hang; should throw or complete
    await #expect(throws: (any Error).self) {
        try await stream.flush()
    }
}

// MARK: - helpers

final class PartialOutputStream: OutputStream {
    var bytes: [UInt8] = []
    let maxWrite: Int

    init(maxWrite: Int) {
        self.maxWrite = maxWrite
    }

    func write(
        from buffer: UnsafeRawPointer,
        byteCount: Int
    ) -> Int {
        let n = min(maxWrite, byteCount)
        let buf = UnsafeRawBufferPointer(start: buffer, count: n)
        bytes.append(contentsOf: buf)
        return n
    }
}

final class ZeroOutputStream: OutputStream {
    func write(
        from buffer: UnsafeRawPointer,
        byteCount: Int
    ) -> Int {
        return 0
    }
}

@Test("BufferedOutputStream position accounts for buffered bytes")
func bufferedOutputStreamPosition() async throws {
    let base = MemoryStream()
    let stream = BufferedOutputStream(baseStream: base, capacity: 8)

    #expect(try stream.position == 0)
    try await stream.write([1, 2, 3])
    #expect(base.position == 0)
    #expect(try stream.position == 3)

    try await stream.flush()
    #expect(try stream.position == 3)
}

@Test("BufferedOutputStream seek flushes before moving")
func bufferedOutputStreamSeekFlushes() async throws {
    let base = MemoryStream()
    let stream = BufferedOutputStream(baseStream: base, capacity: 8)

    try await stream.write([1, 2, 3])
    try await stream.seek(to: 0, from: .begin)

    #expect(stream.buffered == 0)
    #expect(base.position == 0)
    #expect(try await base.read(count: 3) == [1, 2, 3])
}
