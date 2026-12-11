import Testing
@testable import Stream

@Test("Stream")
func stream() async throws {
    let testStream = TestStream()
    let stream = testStream as any Stream
    var input = MutableSpan<UInt8>()
    _ = try await stream.read(to: &input)
    _ = try await stream.write(from: Span())
}

@Test("InputStream")
func inputStream() async throws {
    let testStream = TestStream()
    let inputStream = testStream as any InputStream
    var input = MutableSpan<UInt8>()
    _ = try await inputStream.read(to: &input)
}

@Test("OutputStream")
func outputStream() async throws {
    let testStream = TestStream()
    let outputStream = testStream as any OutputStream
    _ = try await outputStream.write(from: Span())
}
