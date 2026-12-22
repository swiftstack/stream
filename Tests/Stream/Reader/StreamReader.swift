import Testing
@testable import Stream
import UniqueString

@Test("StreamReader readUntilEnd()")
func untilEnd() async throws {
    let helloBytes = [UInt8]("Hello, World!".utf8)
    var stream = MemoryStream(copying: helloBytes.span)
    let bytes = try await stream.readUntilEnd()
    #expect(bytes.array == helloBytes)
}

@Test("StreamReader readUntilEnd(as: UniqueString.self)")
func untilEndAsString() async throws {
    let helloString = "Hello, World!"
    let helloBytes = [UInt8](helloString.utf8)
    var stream = MemoryStream(copying: helloBytes.span)
    let string = try await stream.readUntilEnd(as: UniqueString.self)
    #expect(string.string == helloString)
}

@Test("StreamReader readLine()")
func readLine() throws {
    let lines = "Hello, World!\r\nHello, World!\r\n"
    var stream = MemoryStream(lines)

    expectLine(try stream.readLine(), "Hello, World!")
    expectLine(try stream.readLine(), "Hello, World!")
    expectLine(try stream.readLine(), nil)
}

@Test("StreamReader readLine() without trailing newline")
func readLineWithoutTrailingNewline() throws {
    var stream = MemoryStream("Hello, World!")
    expectLine(try stream.readLine(), "Hello, World!")
    expectLine(try stream.readLine(), nil)
}

@Test("StreamReader readLine() with bare LF")
func readLineBareLF() throws {
    var stream = MemoryStream("a\nb\n")
    expectLine(try stream.readLine(), "a")
    expectLine(try stream.readLine(), "b")
    expectLine(try stream.readLine(), nil)
}

@Test("StreamReader readLine() with bare CR")
func readLineBareCR() throws {
    var stream = MemoryStream("a\rb\r")
    expectLine(try stream.readLine(), "a")
    expectLine(try stream.readLine(), "b")
    expectLine(try stream.readLine(), nil)
}

@Test("StreamReader readLine() with empty lines")
func readLineEmptyLines() throws {
    var stream = MemoryStream("\n\n")
    expectLine(try stream.readLine(), "")
    expectLine(try stream.readLine(), "")
    expectLine(try stream.readLine(), nil)
}

@Test("StreamReader readLine() on an empty stream")
func readLineEmptyStream() throws {
    var stream = MemoryStream(copying: Span())
    expectLine(try stream.readLine(), nil)
}

@Test("StreamReader next(is: Span)")
func nextIsSpan() async throws {
    var stream = MemoryStream("Hello, World!")
    let helloBytes: [UInt8] = [0x48, 0x65, 0x6C, 0x6C, 0x6F] // Hello

    let matches = try await stream.next(is: helloBytes.span)
    #expect(matches)
    let position = stream.position
    #expect(position == 0) // next does not consume

    let wrongBytes: [UInt8] = [0x48, 0x65, 0x6C, 0x6C, 0x70] // Hellp
    let wrongMatches = try await stream.next(is: wrongBytes.span)
    #expect(!wrongMatches)
}

@Test("StreamReader consume(sequence: Span)")
func consumeSequenceSpan() async throws {
    var stream = MemoryStream("Hello, World!")
    let helloBytes: [UInt8] = [0x48, 0x65, 0x6C, 0x6C, 0x6F] // Hello

    let consumed = try await stream.consume(sequence: helloBytes.span)
    #expect(consumed)
    let position = stream.position
    #expect(position == 5)

    let wrongBytes: [UInt8] = [0x48, 0x69] // Hi
    let wrongConsumed = try await stream.consume(sequence: wrongBytes.span)
    #expect(!wrongConsumed)
    let unchanged = stream.position
    #expect(unchanged == 5)
}

@Test("StreamReader consume(sequence: Span) with insufficient data")
func consumeSequenceSpanInsufficientData() async throws {
    var stream = MemoryStream("Hi")
    let tooLong: [UInt8] = [0x48, 0x69, 0x21]

    await #expect(throws: StreamError.insufficientData) {
        _ = try await stream.consume(sequence: tooLong.span)
    }
}

@Test("StreamReader decodes invalid UTF-8 when reading UniqueString")
func readUniqueStringRepairsUTF8() async throws {
    let bytes: [UInt8] = [0x61, 0xFF, 0x62]
    var stream = MemoryStream(copying: bytes.span)
    let string = try await stream.readUntilEnd(as: UniqueString.self)
    #expect(string.string == "a\u{FFFD}b")

    var lineStream = MemoryStream(copying: (bytes + [.lf]).span)
    expectLine(try await lineStream.readLine(), "a\u{FFFD}b")
}

@Test("read integers is big-endian")
func readIntegersBigEndian() async throws {
    var memory = MemoryStream(
        copying: [0x01, 0x02, 0x03, 0x04, 0xFF, 0xFE].span)
    let first = try memory.read(UInt16.self)
    #expect(first == 0x0102)
    let second = try memory.read(UInt16.self)
    #expect(second == 0x0304)
    let third = try memory.read(UInt16.self)
    #expect(third == 0xFFFE)

    var buffered = BufferedInputStream(
        baseStream: MemoryStream(copying: [0x01, 0x02, 0x03, 0x04].span))
    let bufferedFirst = try await buffered.read(UInt16.self)
    #expect(bufferedFirst == 0x0102)
    let bufferedSecond = try await buffered.read(UInt16.self)
    #expect(bufferedSecond == 0x0304)
}

@Test("read Int8 preserves the sign")
func readInt8Sign() async throws {
    var memory = MemoryStream(copying: [0xFF, 0x80, 0x7F].span)
    let minusOne = try memory.read(Int8.self)
    #expect(minusOne == -1)
    let minimum = try memory.read(Int8.self)
    #expect(minimum == -128)
    let maximum = try memory.read(Int8.self)
    #expect(maximum == 127)

    var buffered = BufferedInputStream(
        baseStream: MemoryStream(copying: [0xFF, 0x80, 0x7F].span))
    let bufferedMinusOne = try await buffered.read(Int8.self)
    #expect(bufferedMinusOne == -1)
    let bufferedMinimum = try await buffered.read(Int8.self)
    #expect(bufferedMinimum == -128)
    let bufferedMaximum = try await buffered.read(Int8.self)
    #expect(bufferedMaximum == 127)
}
