import Testing
@testable import Stream

@Test("AllowedBytes from byte set")
func allowedBytesFromSet() async throws {
    let allowed = AllowedBytes(byteSet: [0x41, 0x42, 0x43])
    let stream = MemoryStream("ABCD")

    let bytes = try await stream.read(allowedBytes: allowed)
    #expect(bytes == [0x41, 0x42, 0x43])
}

@Test("AllowedBytes stops at the first disallowed byte")
func allowedBytesBody() async throws {
    let allowed = AllowedBytes(byteSet: [0x41, 0x42])
    let stream = MemoryStream("ABCD")

    let bytes = try await stream.read(allowedBytes: allowed) { buffer in
        [UInt8](buffer)
    }
    #expect(bytes == [0x41, 0x42])
    #expect(try await stream.read(UInt8.self) == 0x43)
}
