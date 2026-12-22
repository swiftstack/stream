public struct BufferedStream<BaseStream: ~Copyable & InputStream & OutputStream>:
    ~Copyable
{
    public var baseStream: BaseStream

    @usableFromInline var input: InputBuffer
    @usableFromInline var output: OutputBuffer

    public init(baseStream: consuming BaseStream, capacity: Int = 4096) {
        self.baseStream = baseStream
        self.input = InputBuffer(capacity: capacity, expandable: true)
        self.output = OutputBuffer(capacity: capacity)
    }

    @inlinable
    @inline(always)
    public mutating func read(
        to buffer: inout MutableSpan<UInt8>
    ) async throws -> Int {
        // A pending write must reach the base stream before we read from
        // it: the usual "write a request, read the response" pattern.
        if output.buffered > 0 {
            try await output.flush(to: &baseStream)
        }
        return try await input.read(to: &buffer, from: &baseStream)
    }

    @inlinable
    @inline(always)
    public mutating func write(
        _ buffer: Span<UInt8>
    ) async throws -> Int {
        try await output.write(buffer, to: &baseStream)
    }

    @inlinable
    @inline(always)
    public mutating func flush() async throws {
        try await output.flush(to: &baseStream)
    }
}

extension BufferedStream: Seekable where BaseStream: ~Copyable & Seekable {
    public var position: Int {
        get throws {
            guard output.buffered == 0 || input.buffered == 0 else {
                throw StreamError.ambiguousPosition
            }
            return output.buffered > 0
                ? try baseStream.position + output.buffered
                : try baseStream.position - input.buffered
        }
    }

    public mutating func seek(to offset: Int, from origin: SeekOrigin) async throws {
        switch origin {
        case .current where offset == 0:
            return

        case .current:
            guard input.buffered == 0 || output.buffered == 0 else {
                throw StreamError.ambiguousPosition
            }
            let delta: Int
            if input.buffered > 0 {
                let (value, overflow) = offset.subtractingReportingOverflow(
                    input.buffered)
                guard !overflow else {
                    throw StreamError.invalidSeekOffset
                }
                delta = value
            } else {
                delta = offset
            }
            try await output.flush(to: &baseStream)
            try await baseStream.seek(to: delta, from: .current)
            input.clear()

        default:
            try await output.flush(to: &baseStream)
            try await baseStream.seek(to: offset, from: origin)
            input.clear()
        }
    }
}
