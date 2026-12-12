import Testing
import UniqueString
@testable import Stream

@Test("SubStreamReader withSubStreamReader(limitedBy:)")
func limitedBy() async throws {
    let stream = MemoryStream("Hello, World!")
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
    let stream = MemoryStream(copying: bytes.span)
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
    let stream = MemoryStream(copying: bytes.span)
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
