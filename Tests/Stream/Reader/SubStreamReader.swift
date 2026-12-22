import Testing
import UniqueString
@testable import Stream

@Test("SubStreamReader withSubStreamReader(limitedBy:)")
func limitedBy() async throws {
    var stream = MemoryStream("Hello, World!")
    let hello = try await stream.withSubStreamReader(limitedBy: 5) { stream in
        return try await stream.readUntilEnd(as: UniqueString.self)
    }
    try stream.consume(count: 2)
    let world = try await stream.readUntilEnd(as: UniqueString.self)
    #expect(hello.string == "Hello")
    #expect(world.string == "World!")
}

@Test("SubStreamReader withSubStreamReader(sizedBy:)")
func readerSizedBy() async throws {
    let bytes = [0x00, 0x05] + [UInt8]("Hello, World!".utf8)
    var stream = MemoryStream(copying: bytes.span)
    let hello = try await stream.withSubStreamReader(sizedBy: UInt16.self) {
        return try await $0.readUntilEnd(as: UniqueString.self)
    }
    try stream.consume(count: 2)
    let world = try await stream.readUntilEnd(as: UniqueString.self)
    #expect(hello.string == "Hello")
    #expect(world.string == "World!")
}

@Test("SubStreamReader withSubStreamReader(sizedBy:includingHeader:)")
func sizedByIncludingHeader() async throws {
    let bytes = [0x00, 0x07] + [UInt8]("Hello, World!".utf8)
    var stream = MemoryStream(copying: bytes.span)
    let hello = try await stream.withSubStreamReader(
        sizedBy: UInt16.self,
        includingHeader: true
    ) { stream in
        return try await stream.readUntilEnd(as: UniqueString.self)
    }
    try stream.consume(count: 2)
    let world = try await stream.readUntilEnd(as: UniqueString.self)
    #expect(hello.string == "Hello")
    #expect(world.string == "World!")
}

@Test("SubStreamReader rejects invalid lengths")
func subStreamReaderInvalidLength() async throws {
    var tooLarge = MemoryStream(
        copying: [UInt8](repeating: 0xFF, count: 8).span)
    await #expect(throws: StreamError.invalidLength) {
        _ = try await tooLarge.withSubStreamReader(sizedBy: UInt64.self) {
            _ in
        }
    }

    var negative = MemoryStream(copying: [0xFF, 0xFF, 0xFF, 0xFF].span)
    await #expect(throws: StreamError.invalidLength) {
        _ = try await negative.withSubStreamReader(sizedBy: Int32.self) {
            _ in
        }
    }

    var smallerThanHeader = MemoryStream(copying: [0x00, 0x01].span)
    await #expect(throws: StreamError.invalidLength) {
        _ = try await smallerThanHeader.withSubStreamReader(
            sizedBy: UInt16.self,
            includingHeader: true
        ) { _ in }
    }

    var stream = MemoryStream("Hello")
    await #expect(throws: StreamError.invalidLength) {
        _ = try await stream.withSubStreamReader(limitedBy: -1) { _ in }
    }
}
