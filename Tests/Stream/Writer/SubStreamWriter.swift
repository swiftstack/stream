import Testing
@testable import Stream

@Test("SubStreamWriter withSubStreamWriter(sizedBy:)")
func writerSizedBy() async throws {
    let message = "Hello, World!"
    var stream = MemoryStream(
        capacity: message.utf8.count + MemoryLayout<UInt16>.size
    )
    try await stream.withSubStreamWriter(sizedBy: UInt16.self) { stream in
        try await stream.write(message)
    }
    #expect(stream.bytes[..<2].elementsEqual([0x00, 0x0D]))
    #expect(stream.bytes[2...].elementsEqual(message.utf8))
}

@Test("SubStreamWriter withSubStreamWriter(sizedBy:includingHeader:)")
func writerSizedByIncludingHeader() async throws {
    let message = "Hello, World!"
    var stream = MemoryStream(
        capacity: message.utf8.count + MemoryLayout<UInt16>.size
    )
    try await stream.withSubStreamWriter(
        sizedBy: UInt16.self,
        includingHeader: true
    ) { stream in
        try await stream.write(message)
    }
    #expect(stream.bytes[..<2].elementsEqual([0x00, 0x0F]))
    #expect(stream.bytes[2...].elementsEqual(message.utf8))
}

private struct UInt8Length: LengthHeader {
    var value: Int

    init(_ value: Int) {
        self.value = value
    }

    init<T: ~Copyable & StreamReader>(from stream: inout T) async throws {
        self.value = Int(try await stream.read(UInt8.self))
    }

    func write<T: ~Copyable & StreamWriter>(to stream: inout T) async throws {
        try await stream.write(UInt8(value))
    }
}

@Test("SubStreamWriter LengthHeader writes the payload length")
func writerLengthHeader() async throws {
    var stream = MemoryStream(capacity: 8)
    try await stream.withSubStreamWriter(sizedBy: UInt8Length.self) { output in
        try output.writeAll([1, 2, 3].span)
    }
    #expect(stream.bytes[0] == 3)
    #expect(stream.bytes[1..<4].elementsEqual([1, 2, 3]))
}

@Test("SubStreamWriter rejects lengths that do not fit the header")
func subStreamWriterInvalidLength() async throws {
    var stream = MemoryStream()
    await #expect(throws: StreamError.invalidLength) {
        try await stream.withSubStreamWriter(sizedBy: UInt8.self) { output in
            try output.writeAll(
                [UInt8](repeating: 1, count: 256).span)
        }
    }
    #expect(stream.byteCount == 0)

    await #expect(throws: StreamError.invalidLength) {
        try await stream.withSubStreamWriter(
            sizedBy: UInt8.self,
            includingHeader: true
        ) { output in
            try output.writeAll(
                [UInt8](repeating: 1, count: 255).span)
        }
    }
    #expect(stream.byteCount == 0)
}
