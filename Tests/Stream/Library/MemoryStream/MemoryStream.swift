import Testing
@testable import Stream

@Test("MemoryStream Type")
func memoryStreamType() async throws {
    let stream = MemoryStream()
    #expect(typeName(of: stream) == "MemoryStream")
}

@Test("MemoryStream InputStream conformance")
func memoryStreamInputStreamConformance() async throws {
    let stream = MemoryStream()
    requireInputStream(stream)
}

@Test("MemoryStream OutputStream conformance")
func memoryStreamOutputStreamConformance() async throws {
    let stream = MemoryStream()
    requireOutputStream(stream)
}

@Test("MemoryStream initial size")
func memoryStreamInitialSize() async throws {
    let stream = MemoryStream()
    #expect(stream.capacity == 0)
    #expect(stream.position == 0)
    #expect(stream.available == 0)
}

@Test("MemoryStream write empty array")
func memoryStreamWriteEmptyArray() async throws {
    var stream = MemoryStream()
    let written = try stream.write([Int](), byteCount: 0)
    #expect(written == 0)
}

@Test("MemoryStream read from empty stream")
func memoryStreamReadFromEmptyStream() async throws {
    var stream = MemoryStream()
    var buffer: [UInt8] = [0]

    let read = try buffer.withMutableSpan(1) { span in
        try stream.read(to: &span)
    }
    #expect(read == 0)
}

@Test("MemoryStream seek")
func memoryStreamSeek() async throws {
    var stream = MemoryStream(capacity: 4)
    requireSeekable(stream)
    #expect(stream.position == 0)
    #expect(stream.available == 4)

    _ = try stream.write([1, 2, 3, 4], byteCount: 4)
    #expect(stream.position == 4)
    #expect(stream.available == 0)

    try stream.seek(to: 1, from: .begin)
    #expect(stream.position == 1)
    #expect(stream.available == 3)

    try stream.seek(to: 2, from: .current)
    #expect(stream.position == 3)
    #expect(stream.available == 1)

    try stream.seek(to: -4, from: .end)
    #expect(stream.position == 0)
    #expect(stream.available == 4)

    #expect(throws: StreamError.invalidSeekOffset) {
        try stream.seek(to: -1, from: .begin)
    }

    #expect(throws: StreamError.invalidSeekOffset) {
        try stream.seek(to: 5, from: .begin)
    }

    #expect(throws: StreamError.invalidSeekOffset) {
        try stream.seek(to: -1, from: .current)
    }

    #expect(throws: StreamError.invalidSeekOffset) {
        try stream.seek(to: 5, from: .current)
    }

    #expect(throws: StreamError.invalidSeekOffset) {
        try stream.seek(to: 1, from: .end)
    }

    #expect(throws: StreamError.invalidSeekOffset) {
        try stream.seek(to: -5, from: .end)
    }
}

@Test("MemoryStream write")
func memoryStreamWrite() async throws {
    var stream = MemoryStream(capacity: 4)
    let data: [UInt8] = [1, 2, 3, 4]

    let written = try stream.write(data.span.extracting(first: 4))
    #expect(written == 4)

    var buffer = [UInt8](repeating: 0, count: 4)
    try stream.seek(to: 0, from: .begin)
    _ = try buffer.withMutableSpan(4) { span in
        try stream.read(to: &span)
    }
    #expect(buffer == [1, 2, 3, 4])

    buffer = [UInt8](repeating: 0, count: 4)
    try stream.seek(to: 0, from: .begin)

    let writtenFirst = try stream.write(data.span.extracting(first: 2))
    #expect(writtenFirst == 2)
    try stream.seek(to: 0, from: .begin)
    _ = try buffer.withMutableSpan(2) { span in
        try stream.read(to: &span)
    }
    #expect(buffer == [1, 2, 0, 0])

    try stream.seek(to: -2, from: .end)
    let rest = data[2...]
    let writtenLast = try stream.write(rest.span.extracting(first: 2))
    #expect(writtenLast == 2)
    try stream.seek(to: -2, from: .end)
    _ = try buffer.withMutableSpan { span in
        var tail = span._mutatingExtracting(droppingFirst: 2)
        return try stream.read(to: &tail)
    }
    #expect(buffer == data)
}

@Test("MemoryStream read")
func memoryStreamRead() async throws {
    var stream = MemoryStream(capacity: 4)
    let data: [UInt8] = [1, 2, 3, 4]
    _ = try stream.write(data.span.extracting(first: 4))

    var buffer = [UInt8](repeating: 0, count: 4)
    try stream.seek(to: 0, from: .begin)

    let readAll = try buffer.withMutableSpan(4) { span in
        try stream.read(to: &span)
    }
    #expect(readAll == 4)
    #expect(buffer == data)
    #expect(stream.position == 4)
    #expect(stream.available == 0)

    buffer = [UInt8](repeating: 0, count: 4)
    try stream.seek(to: 0, from: .begin)

    let readPart = try buffer.withMutableSpan(2) { span in
        try stream.read(to: &span)
    }
    #expect(readPart == 2)
    #expect(buffer == [1, 2, 0, 0])
    #expect(stream.position == 2)
    #expect(stream.available == 2)

    let readTail = try buffer.withMutableSpan { span in
        var tail = span._mutatingExtracting(droppingFirst: 2)
        return try stream.read(to: &tail)
    }
    #expect(readTail == 2)
    #expect(buffer == data)
    #expect(stream.position == 4)
    #expect(stream.available == 0)
}

@Test("MemoryStream reallocate")
func memoryStreamReallocate() async throws {
    var stream = MemoryStream()
    let data: [UInt8] = [1, 2, 3, 4, 5, 6, 7, 8]

    #expect(stream.capacity == 0)
    #expect(stream.position == 0)

    _ = try stream.write(data.span)
    #expect(stream.capacity == 256)
    #expect(stream.position == 8)
    #expect(stream.available == 248)

    let data300 = [UInt8](repeating: 111, count: 300)

    _ = try stream.write(data300.span)
    // Growth is based on the bytes needed from the current position, not on
    // the old capacity plus the write size.
    #expect(stream.capacity == 512)
    #expect(stream.position == 308)
    #expect(stream.available == 204)

    var buffer = [UInt8](repeating: 0, count: 308)
    try stream.seek(to: 0, from: .begin)
    _ = try buffer.withMutableSpan { span in
        try stream.read(to: &span)
    }
    #expect(buffer == [1, 2, 3, 4, 5, 6, 7, 8] + data300)
    #expect(stream.capacity == 512)
    #expect(stream.position == 308)
    #expect(stream.available == 204)
}

@Test("MemoryStream capacity")
func memoryStreamCapacity() async throws {
    var stream = MemoryStream(capacity: 4)
    let data: [UInt8] = [1, 2, 3, 4]
    _ = try stream.write(data.span.extracting(first: 2))

    #expect(throws: StreamError.notEnoughSpace) {
        try stream.writeAll(data.span)
    }
}

@Test("MemoryStream trivial")
func memoryStreamTrivial() async throws {
    var stream = MemoryStream()
    var buffer = [UInt8](repeating: 0, count: 8)

    _ = try stream.write(0x0102030405060708)
    try stream.seek(to: 0, from: .begin)
    let readEight = try buffer.withMutableSpan(8) { span in
        try stream.read(to: &span)
    }
    #expect(readEight == 8)
    #expect(buffer == [1, 2, 3, 4, 5, 6, 7, 8])

    try stream.seek(to: 0, from: .begin)
    try stream.write(Int.max)
    try stream.write(Int8.max)
    try stream.write(Int16.max)
    try stream.write(Int32.max)
    try stream.write(Int64.max)
    try stream.write(UInt.max)
    try stream.write(UInt8.max)
    try stream.write(UInt16.max)
    try stream.write(UInt32.max)
    try stream.write(UInt64.max)

    try stream.seek(to: 0, from: .begin)
    #expect(try stream.read(Int.self) == Int.max)
    #expect(try stream.read(Int8.self) == Int8.max)
    #expect(try stream.read(Int16.self) == Int16.max)
    #expect(try stream.read(Int32.self) == Int32.max)
    #expect(try stream.read(Int64.self) == Int64.max)
    #expect(try stream.read(UInt.self) == UInt.max)
    #expect(try stream.read(UInt8.self) == UInt8.max)
    #expect(try stream.read(UInt16.self) == UInt16.max)
    #expect(try stream.read(UInt32.self) == UInt32.max)
    #expect(try stream.read(UInt64.self) == UInt64.max)
}

@Test("MemoryStream read signed")
func memoryStreamReadSigned() async throws {
    var stream = MemoryStream(reservingCapacity: 7)
    try stream.write(Int8.min)
    try stream.write(Int16.min)
    try stream.write(Int32.min)

    try stream.seek(to: 0, from: .begin)
    #expect(try stream.read(Int8.self) == Int8.min)
    #expect(try stream.read(Int16.self) == Int16.min)
    #expect(try stream.read(Int32.self) == Int32.min)
}

@Test("MemoryStream buffer")
func memoryStreamBuffer() async throws {
    var stream = MemoryStream(capacity: 4)
    let data: [UInt8] = [1, 2, 3, 4]

    _ = try stream.write(data.span.extracting(first: 4))
    #expect([1, 2, 3, 4] == stream.bytes)

    var buffer = [UInt8](repeating: 0, count: 4)
    _ = try buffer.withMutableSpan(4) { span in
        try stream.read(to: &span)
    }
    #expect([1, 2, 3, 4] == stream.bytes)
}

@Test("MemoryStream byte")
func memoryStreamByte() async throws {
    var stream = MemoryStream(reservingCapacity: 0)

    #expect(throws: Never.self) {
        _ = try stream.write(UInt8(42))
    }
}

@Test("MemoryStream empty writes")
func memoryStreamEmptyWrites() throws {
    var stream = MemoryStream()
    try stream.writeAll([UInt8]().span)
    try stream.write("")
    #expect(stream.position == 0)
}

@Test("MemoryStream from empty string")
func memoryStreamEmptyString() throws {
    let stream = MemoryStream("")
    #expect(stream.position == 0)
    #expect(stream.capacity == 0)
}

@Test("MemoryStream non-expandable write byte")
func memoryStreamNonExpandable() throws {
    var stream = MemoryStream(capacity: 2)
    try stream.writeAll([UInt8](repeating: 1, count: 2).span)
    #expect(throws: (any Error).self) {
        try stream.write(UInt8(1))
    }
}

@Test("MemoryStream init from bytes")
func memoryStreamInitFromBytes() throws {
    var stream = MemoryStream(copying: [1, 2, 3, 4, 5].span)
    #expect(stream.position == 0)
    #expect(stream.capacity == 5)
    let bytes = try stream.read(count: 5)
    #expect(bytes.array == [1, 2, 3, 4, 5])
}

// MARK: - written extent

// `capacity` is allocation size, not the amount of data in the stream.
// Reads must stop at the written data (and report end of file), while `seek`
// may move past it: a later write zero-fills the gap.

@Test("MemoryStream reads stop at the written data")
func memoryStreamReadStopsAtWrittenData() throws {
    var stream = MemoryStream()
    try stream.write("hello")
    try stream.seek(to: 0, from: .begin)
    #expect(stream.remain == 5)

    let bytes = try stream.read(count: 5)
    #expect(bytes.array == Array("hello".utf8))
    #expect(stream.remain == 0)
}

@Test("MemoryStream reads past the written data report end of file")
func memoryStreamReadPastWrittenDataThrows() throws {
    var stream = MemoryStream()
    try stream.write("hello")
    try stream.seek(to: 0, from: .begin)
    _ = try stream.read(count: 5)

    #expect(throws: StreamError.insufficientData) {
        _ = try stream.read(count: 1)
    }
    #expect(throws: StreamError.insufficientData) {
        _ = try stream.read(UInt8.self)
    }
}

@Test("MemoryStream read(count:) does not cross the end of the written data")
func memoryStreamReadPartialThrows() throws {
    var stream = MemoryStream()
    try stream.write("abc")
    try stream.seek(to: 2, from: .begin)

    #expect(throws: StreamError.insufficientData) {
        _ = try stream.read(count: 2)
    }
}

@Test("MemoryStream readUntilEnd() returns only the written data")
func memoryStreamReadUntilEndStopsAtWrittenData() throws {
    var stream = MemoryStream()
    try stream.write("hello")
    try stream.seek(to: 0, from: .begin)

    let bytes = try stream.readUntilEnd(body: { $0.copiedArray() })
    #expect(bytes == Array("hello".utf8))
}

@Test("MemoryStream cache(count:) is limited by the written data")
func memoryStreamCacheLimitedByWrittenData() throws {
    var stream = MemoryStream()
    try stream.write("ab")
    try stream.seek(to: 0, from: .begin)

    #expect(try stream.cache(count: 2))
    #expect(try stream.cache(count: 3) == false)
}

@Test("MemoryStream isEOF is true at the end of the written data")
func memoryStreamIsEOFAtWrittenDataEnd() throws {
    var stream = MemoryStream()
    try stream.write("abc")
    try stream.seek(to: 0, from: .begin)
    _ = try stream.read(count: 3)

    let isEOF = stream.isEOF
    #expect(isEOF)
}

@Test("MemoryStream withUnsafeBufferPointer exposes the written data after reads")
func memoryStreamSnapshotKeepsWrittenData() throws {
    var stream = MemoryStream()
    try stream.write("abcdef")
    try stream.seek(to: 2, from: .begin)
    _ = try stream.read(count: 2)

    let snapshot = stream.writtenBytes
    #expect(snapshot == Array("abcdef".utf8))
}

@Test("MemoryStream fixed capacity reads stop at the written data")
func memoryStreamFixedCapacityReadStopsAtWrittenData() throws {
    var stream = MemoryStream(capacity: 8)
    try stream.write("abc")
    try stream.seek(to: 0, from: .begin)

    #expect(throws: StreamError.insufficientData) {
        _ = try stream.read(count: 6)
    }
}

@Test("MemoryStream seek may move past the written data")
func memoryStreamSeekPastWrittenDataIsAllowed() throws {
    var stream = MemoryStream()
    try stream.write("abc")
    try stream.seek(to: 6, from: .begin)

    #expect(stream.position == 6)
}

@Test("MemoryStream reads from beyond the written data report end of file")
func memoryStreamReadFromGapThrows() throws {
    var stream = MemoryStream()
    try stream.write("abc")
    try stream.seek(to: 6, from: .begin)

    #expect(throws: StreamError.insufficientData) {
        _ = try stream.read(count: 1)
    }
}

@Test("MemoryStream write after seeking past the written data zero-fills the gap")
func memoryStreamWriteAfterSeekZeroFillsGap() throws {
    var stream = MemoryStream(reservingCapacity: 8)
    try stream.write("abc")

    // Poison the not-yet-written area so the test does not depend on what the
    // allocator happens to return.
    stream.storage[3] = 0xAA
    stream.storage[4] = 0xAA
    stream.storage[5] = 0xAA

    try stream.seek(to: 6, from: .begin)
    try stream.write("x")
    try stream.seek(to: 0, from: .begin)

    let bytes = try stream.read(count: 7)
    let expected = Array("abc".utf8) + [0, 0, 0] + Array("x".utf8)
    #expect(bytes.array == expected)
}

@Test("MemoryStream overwriting data keeps the written extent")
func memoryStreamOverwriteKeepsWrittenExtent() throws {
    var stream = MemoryStream()
    try stream.write("abc")
    try stream.seek(to: 0, from: .begin)
    try stream.write("Z")

    #expect(stream.byteCount == 3)
    #expect(stream.position == 1)

    try stream.seek(to: 0, from: .begin)
    let bytes = try stream.read(count: 3)
    #expect(bytes.array == Array("Zbc".utf8))
}

@Test("MemoryStream read(to:byteCount:) stops at the written data")
func memoryStreamReadToStopsAtWrittenData() throws {
    var stream = MemoryStream(capacity: 8)
    try stream.write("abc")
    try stream.seek(to: 0, from: .begin)

    var buffer = [UInt8](repeating: 0, count: 8)
    let read = try buffer.withMutableSpan(8) { span in
        try stream.read(to: &span)
    }

    #expect(read == 3)
    #expect(Array(buffer[..<read]) == Array("abc".utf8))
}

@Test("MemoryStream seek to end counts written data, not capacity")
func memoryStreamSeekEndUsesByteCount() async throws {
    var stream = MemoryStream(capacity: 16)

    try stream.seek(to: 0, from: .end)
    #expect(stream.position == 0)

    #expect(throws: StreamError.invalidSeekOffset) {
        try stream.seek(to: -1, from: .end)
    }

    _ = try stream.write([1, 2, 3, 4, 5], byteCount: 5)

    try stream.seek(to: -2, from: .end)
    #expect(stream.position == 3)

    try stream.seek(to: 2, from: .end)
    #expect(stream.position == 7)

    #expect(throws: StreamError.invalidSeekOffset) {
        try stream.seek(to: 12, from: .end)
    }
}

@Test("MemoryStream seek overflow")
func memoryStreamSeekOverflow() throws {
    var stream = MemoryStream(capacity: 4)
    _ = try stream.write([1], byteCount: 1)
    #expect(stream.position == 1)

    #expect(throws: StreamError.invalidSeekOffset) {
        try stream.seek(to: Int.max, from: .current)
    }
    #expect(stream.position == 1)

    #expect(throws: StreamError.invalidSeekOffset) {
        try stream.seek(to: Int.max, from: .end)
    }
    #expect(stream.position == 1)

    #expect(throws: StreamError.invalidSeekOffset) {
        try stream.seek(to: Int.min, from: .begin)
    }
    #expect(stream.position == 1)
}

@Test("MemoryStream rejects negative counts")
func memoryStreamNegativeCounts() throws {
    var stream = MemoryStream("Hello")

    #expect(throws: StreamError.invalidArgument) {
        _ = try stream.cache(count: -1)
    }
    #expect(throws: StreamError.invalidArgument) {
        _ = try stream.peek(count: -1) { $0.count }
    }
    #expect(throws: StreamError.invalidArgument) {
        _ = try stream.read(count: -1)
    }
    #expect(throws: StreamError.invalidArgument) {
        try stream.consume(count: -1)
    }
    #expect(stream.position == 0)
}

@Test("MemoryStream growth after seeking accounts for the position")
func memoryStreamGrowthAfterSeek() throws {
    var stream = MemoryStream(reservingCapacity: 300)
    try stream.seek(to: 299, from: .begin)
    try stream.writeAll([1, 2].span)
    #expect(stream.capacity == 600)
    #expect(stream.position == 301)
    #expect(stream.byteCount == 301)
    #expect(stream.storage[298] == 0)
    #expect(stream.storage[299] == 1)
    #expect(stream.storage[300] == 2)
}

@Test("MemoryStream takes ownership of an array")
func memoryStreamTakingArray() throws {
    var bytes = UniqueArray<UInt8>()
    bytes.append(1)
    bytes.append(2)
    bytes.append(3)
    var stream = MemoryStream(taking: bytes)
    #expect(stream.capacity == 3)
    #expect(stream.byteCount == 3)
    #expect(try stream.read(count: 3).array == [1, 2, 3])
}
