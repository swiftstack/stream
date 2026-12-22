import Testing
@testable import Stream

@Test("AllowedBytes from byte set")
func allowedBytesFromSet() async throws {
    let allowed = AllowedBytes(byteSet: [0x41, 0x42, 0x43])
    var stream = MemoryStream("ABCD")

    let bytes = try await stream.read(allowedBytes: allowed)
    #expect(bytes.array == [0x41, 0x42, 0x43])
}

@Test("AllowedBytes stops at the first disallowed byte")
func allowedBytesBody() async throws {
    let allowed = AllowedBytes(byteSet: [0x41, 0x42])
    var stream = MemoryStream("ABCD")

    let bytes = try await stream.read(allowedBytes: allowed) { buffer in
        buffer.copiedArray()
    }
    #expect(bytes == [0x41, 0x42])
    #expect(try stream.read(UInt8.self) == 0x43)
}
