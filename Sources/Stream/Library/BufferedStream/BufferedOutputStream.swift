public struct BufferedOutputStream<BaseStream: ~Copyable & OutputStream>:
    ~Copyable
{
    public var baseStream: BaseStream

    @usableFromInline var buffer: OutputBuffer

    public var buffered: Int {
        buffer.buffered
    }

    public var allocated: Int {
        buffer.allocated
    }

    var available: Int {
        buffer.available
    }

    public init(baseStream: consuming BaseStream, capacity: Int = 256) {
        self.baseStream = baseStream
        self.buffer = OutputBuffer(capacity: capacity)
    }
}

extension BufferedOutputStream: OutputStream where BaseStream: ~Copyable {
    public mutating func write(
        _ buffer: Span<UInt8>
    ) async throws -> Int {
        try await self.buffer.write(buffer, to: &baseStream)
    }
}

extension BufferedOutputStream: Seekable where BaseStream: ~Copyable & Seekable {
    public var position: Int {
        get throws {
            try baseStream.position + buffer.buffered
        }
    }

    public mutating func seek(to offset: Int, from origin: SeekOrigin) async throws {
        switch origin {
        case .current where offset == 0:
            return
        default:
            try await buffer.flush(to: &baseStream)
            try await baseStream.seek(to: offset, from: origin)
        }
    }
}
