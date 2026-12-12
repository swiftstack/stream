import Testing
@testable import Stream
import UniqueString

@Test("StreamReader readUntilEnd()")
func untilEnd() async throws {
    let helloBytes = [UInt8]("Hello, World!".utf8)
    let stream = MemoryStream(copying: helloBytes.span)
    let bytes = try await stream.readUntilEnd()
    #expect(bytes.array == helloBytes)
}

@Test("StreamReader readUntilEnd(as: UniqueString.self)")
func untilEndAsString() async throws {
    let helloString = "Hello, World!"
    let helloBytes = [UInt8](helloString.utf8)
    let stream = MemoryStream(copying: helloBytes.span)
    let string = try await stream.readUntilEnd(as: UniqueString.self)
    #expect(string.string == helloString)
}

@Test("StreamReader readLine()")
func readLine() throws {
    let lines = "Hello, World!\r\nHello, World!\r\n"
    let stream = MemoryStream(lines)

    expectLine(try stream.readLine(), "Hello, World!")
    expectLine(try stream.readLine(), "Hello, World!")
    expectLine(try stream.readLine(), nil)
}

@Test("StreamReader readLine() without trailing newline")
func readLineWithoutTrailingNewline() throws {
    let stream = MemoryStream("Hello, World!")
    expectLine(try stream.readLine(), "Hello, World!")
    expectLine(try stream.readLine(), nil)
}

@Test("StreamReader readLine() with bare LF")
func readLineBareLF() throws {
    let stream = MemoryStream("a\nb\n")
    expectLine(try stream.readLine(), "a")
    expectLine(try stream.readLine(), "b")
    expectLine(try stream.readLine(), nil)
}

@Test("StreamReader readLine() with bare CR")
func readLineBareCR() throws {
    let stream = MemoryStream("a\rb\r")
    expectLine(try stream.readLine(), "a")
    expectLine(try stream.readLine(), "b")
    expectLine(try stream.readLine(), nil)
}

@Test("StreamReader readLine() with empty lines")
func readLineEmptyLines() throws {
    let stream = MemoryStream("\n\n")
    expectLine(try stream.readLine(), "")
    expectLine(try stream.readLine(), "")
    expectLine(try stream.readLine(), nil)
}

@Test("StreamReader readLine() on an empty stream")
func readLineEmptyStream() throws {
    let stream = MemoryStream(copying: Span())
    expectLine(try stream.readLine(), nil)
}
