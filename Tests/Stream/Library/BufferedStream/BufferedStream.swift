import Testing
@testable import Stream

@Test("BufferedStream")
func bufferedStream() async throws {
    let stream = BufferedStream(baseStream: TestStream(), capacity: 10)

    let result = try await stream.write(from: [0, 1, 2, 3, 4], byteCount: 5)
    #expect(result == 5)
    #expect(stream.outputStream.buffered == 5)

    await #expect(throws: StreamError.insufficientData) {
        _ = try await stream.read(count: 5)
    }
    #expect(stream.inputStream.buffered == 0)
    try await stream.outputStream.flush()
    #expect(stream.outputStream.buffered == 0)
    let readFive = try await stream.read(count: 5)
    #expect(readFive.array == [0, 1, 2, 3, 4])
    #expect(stream.inputStream.buffered == 0)
}

@Test("BufferedStream default capacity")
func bufferedStreamDefaultCapacity() async throws {
    let stream = BufferedStream(baseStream: TestStream())
    #expect(stream.inputStream.allocated == 4096)
    #expect(stream.inputStream.buffered == 0)
    #expect(stream.outputStream.allocated == 4096)
    #expect(stream.outputStream.buffered == 0)
}

@Test("BufferedStream seek moves the base stream exactly once")
func bufferedStreamSeekRelative() async throws {
    let memory = MemoryStream()
    let stream = BufferedStream(baseStream: memory, capacity: 4)

    _ = try await stream.write(from: [0, 1, 2, 3, 4, 5, 6, 7], byteCount: 8)
    try await stream.flush()

    try await stream.seek(to: 4, from: .current)
    #expect(try stream.position == 12)
    #expect(memory.position == 12)
}

@Test("BufferedStream position accounts for both buffers")
func bufferedStreamPosition() async throws {
    let memory = MemoryStream(reservingCapacity: 16)
    let stream = BufferedStream(baseStream: memory, capacity: 2)

    #expect(try stream.position == 0)

    _ = try await stream.write(from: [0, 1, 2], byteCount: 3)
    #expect(stream.outputStream.buffered == 1)
    #expect(memory.position == 2)
    #expect(try stream.position == 3)

    try await stream.flush()
    #expect(stream.outputStream.buffered == 0)
    #expect(memory.position == 3)
    #expect(memory.byteCount == 3)

    try await stream.seek(to: .begin)
    #expect(try stream.position == 0)

    _ = try await stream.read(count: 1)
    #expect(stream.inputStream.buffered == 1)
    #expect(memory.position == 2)
    #expect(try stream.position == 1)
}

@Test("BufferedStream seek clears buffered input")
func bufferedStreamSeekClearsInput() async throws {
    let memory = MemoryStream([0, 1, 2, 3, 4, 5, 6, 7].span)
    let stream = BufferedStream(baseStream: memory, capacity: 8)

    let readThree = try await stream.read(count: 3)
    #expect(readThree.array == [0, 1, 2])
    #expect(stream.inputStream.buffered == 5)

    try await stream.seek(to: .begin)
    #expect(stream.inputStream.buffered == 0)
    #expect(try stream.position == 0)
    let readTwo = try await stream.read(count: 2)
    #expect(readTwo.array == [0, 1])
}

@Test("BufferedStream position is ambiguous with both buffers non-empty")
func bufferedStreamPositionAmbiguous() async throws {
    let memory = MemoryStream(reservingCapacity: 16)
    _ = try memory.write(from: [1, 2, 3, 4], byteCount: 4)
    try await memory.seek(to: .begin)
    let stream = BufferedStream(baseStream: memory, capacity: 4)

    _ = try await stream.write(from: [9, 9, 9], byteCount: 3)
    _ = try await stream.read(count: 1)
    #expect(stream.outputStream.buffered > 0)
    #expect(stream.inputStream.buffered > 0)

    #expect(throws: StreamError.ambiguousPosition) {
        _ = try stream.position
    }

    try await stream.flush()
    #expect(try stream.position == 4)
}
