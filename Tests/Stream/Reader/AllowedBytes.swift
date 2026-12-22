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

@Test("AllowedBytes covers every byte value")
func allowedBytesAllValues() async throws {
    let all = Set<UInt8>(UInt8.min...UInt8.max)
    let allowedAll = AllowedBytes(byteSet: all)
    for byte in UInt8.min...UInt8.max {
        #expect(allowedAll.contains(byte))
    }

    let empty = AllowedBytes(byteSet: [])
    for byte in UInt8.min...UInt8.max {
        #expect(!empty.contains(byte))
    }
}

@Test("AllowedBytes from an ASCII table")
func allowedBytesFromTable() async throws {
    var table = AllowedASCII(repeating: false)
    table[0] = true
    table[255] = true
    let allowed = AllowedBytes(asciiTable: table)
    #expect(allowed.contains(0))
    #expect(!allowed.contains(1))
    #expect(allowed.contains(255))
    var stream = MemoryStream(copying: [0, 1, 255].span)
    #expect(try await stream.read(allowedBytes: allowed).array == [0])
}
