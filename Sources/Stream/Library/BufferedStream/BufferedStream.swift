public final class BufferedStream<BaseStream: Stream> {
    public let inputStream: BufferedInputStream<BaseStream>
    public let outputStream: BufferedOutputStream<BaseStream>

    public init(baseStream: BaseStream, capacity: Int = 4096) {
        inputStream = BufferedInputStream(
            baseStream: baseStream, capacity: capacity)
        outputStream = BufferedOutputStream(
            baseStream: baseStream, capacity: capacity)
    }

    @inline(always)
    public func read(
        to buffer: inout MutableSpan<UInt8>
    ) async throws -> Int {
        try await inputStream.read(to: &buffer)
    }

    @inline(always)
    public func write(
        from buffer: Span<UInt8>
    ) async throws -> Int {
        try await outputStream.write(from: buffer)
    }

    @inline(always)
    public func flush() async throws {
        try await outputStream.flush()
    }
}
