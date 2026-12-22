import Testing
@testable import Stream

@Test("BufferedStream")
func bufferedStream() async throws {
    var stream = BufferedStream(baseStream: TestStream(), capacity: 10)

    let result = try await stream.write([0, 1, 2, 3, 4], byteCount: 5)
    #expect(result == 5)
    #expect(stream.output.buffered == 5)

    await #expect(throws: StreamError.insufficientData) {
        _ = try await stream.read(count: 5)
    }
    #expect(stream.input.buffered == 0)
    try await stream.flush()
    #expect(stream.output.buffered == 0)
    let readFive = try await stream.read(count: 5)
    #expect(readFive.array == [0, 1, 2, 3, 4])
    #expect(stream.input.buffered == 0)
}

@Test("BufferedStream reads negative signed integers")
func bufferedStreamReadSignedInteger() async throws {
    let bytes: [UInt8] = [0xFF, 0xFF, 0xFE]
    var stream = BufferedStream(
        baseStream: MemoryStream(copying: bytes.span),
        capacity: 2)

    #expect(try await stream.read(Int8.self) == -1)
    #expect(try await stream.read(Int16.self) == -2)
}

@Test("BufferedStream default capacity")
func bufferedStreamDefaultCapacity() async throws {
    let stream = BufferedStream(baseStream: TestStream())
    #expect(stream.input.allocated == 4096)
    #expect(stream.input.buffered == 0)
    #expect(stream.output.allocated == 4096)
    #expect(stream.output.buffered == 0)
}

@Test("BufferedStream seek moves the base stream exactly once")
func bufferedStreamSeekRelative() async throws {
    let memory = MemoryStream()
    var stream = BufferedStream(baseStream: memory, capacity: 4)

    _ = try await stream.write([0, 1, 2, 3, 4, 5, 6, 7], byteCount: 8)
    try await stream.flush()

    try await stream.seek(to: 4, from: .current)
    #expect(try stream.position == 12)
    #expect(stream.baseStream.position == 12)
}

@Test("BufferedStream position accounts for both buffers")
func bufferedStreamPosition() async throws {
    let memory = MemoryStream(reservingCapacity: 16)
    var stream = BufferedStream(baseStream: memory, capacity: 2)

    #expect(try stream.position == 0)

    _ = try await stream.write([0, 1, 2], byteCount: 3)
    #expect(stream.output.buffered == 1)
    #expect(stream.baseStream.position == 2)
    #expect(try stream.position == 3)

    try await stream.flush()
    #expect(stream.output.buffered == 0)
    #expect(stream.baseStream.position == 3)
    #expect(stream.baseStream.byteCount == 3)

    try await stream.seek(to: .begin)
    #expect(try stream.position == 0)

    _ = try await stream.read(count: 1)
    #expect(stream.input.buffered == 1)
    #expect(stream.baseStream.position == 2)
    #expect(try stream.position == 1)
}

@Test("BufferedStream seek backward relative to buffered input")
func bufferedStreamSeekBackward() async throws {
    let memory = MemoryStream(copying: [0, 1, 2, 3, 4, 5, 6, 7].span)
    var stream = BufferedStream(baseStream: memory, capacity: 8)

    let readThree = try await stream.read(count: 3)
    #expect(readThree.array == [0, 1, 2])
    #expect(stream.input.buffered == 5)

    try await stream.seek(to: -2, from: .current)
    #expect(stream.input.buffered == 0)
    #expect(try stream.position == 1)

    let readOne = try await stream.read(count: 1)
    #expect(readOne.array == [1])
    #expect(try stream.position == 2)
}

@Test("BufferedStream seek clears buffered input")
func bufferedStreamSeekClearsInput() async throws {
    let memory = MemoryStream(copying: [0, 1, 2, 3, 4, 5, 6, 7].span)
    var stream = BufferedStream(baseStream: memory, capacity: 8)

    let readThree = try await stream.read(count: 3)
    #expect(readThree.array == [0, 1, 2])
    #expect(stream.input.buffered == 5)

    try await stream.seek(to: .begin)
    #expect(stream.input.buffered == 0)
    #expect(try stream.position == 0)
    let readTwo = try await stream.read(count: 2)
    #expect(readTwo.array == [0, 1])
}

@Test("BufferedStream position is ambiguous with both buffers non-empty")
func bufferedStreamPositionAmbiguous() async throws {
    var memory = MemoryStream(reservingCapacity: 16)
    _ = try memory.write([1, 2, 3, 4], byteCount: 4)
    try await memory.seek(to: .begin)
    var stream = BufferedStream(baseStream: memory, capacity: 4)

    _ = try await stream.write([9, 9, 9], byteCount: 3)
    _ = try await stream.read(count: 1)
    #expect(stream.output.buffered > 0)
    #expect(stream.input.buffered > 0)

    #expect(throws: StreamError.ambiguousPosition) {
        _ = try stream.position
    }

    try await stream.flush()
    #expect(try stream.position == 4)
}
