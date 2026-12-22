public struct BufferedInputStream<BaseStream: ~Copyable & InputStream>:
    ~Copyable
{
    public var baseStream: BaseStream

    @usableFromInline var buffer: InputBuffer

    public var allocated: Int {
        buffer.allocated
    }

    public var buffered: Int {
        buffer.buffered
    }

    public var used: Int {
        buffer.used
    }

    public init(
        baseStream: consuming BaseStream,
        capacity: Int = 256,
        expandable: Bool = true
    ) {
        self.baseStream = baseStream
        self.buffer = InputBuffer(capacity: capacity, expandable: expandable)
    }

    public mutating func clear() {
        buffer.clear()
    }

    mutating func feed() async throws -> Bool {
        try await buffer.feed(from: &baseStream)
    }
}

extension BufferedInputStream: InputStream where BaseStream: ~Copyable {
    public mutating func read(
        to buffer: inout MutableSpan<UInt8>
    ) async throws -> Int {
        try await self.buffer.read(to: &buffer, from: &baseStream)
    }
}

extension BufferedInputStream: Seekable where BaseStream: ~Copyable & Seekable {
    public var position: Int {
        get throws {
            try baseStream.position - buffer.buffered
        }
    }

    public mutating func seek(to offset: Int, from origin: SeekOrigin) async throws {
        switch origin {
        case .current where offset == 0:
            return

        case .current where offset >= 0 && offset <= buffer.buffered:
            buffer.advanceReadPosition(by: offset)

        case .current where offset > buffer.buffered:
            let delta = offset - buffer.buffered
            buffer.clear()
            try await baseStream.seek(to: delta, from: .current)

        default:
            buffer.clear()
            try await baseStream.seek(to: offset, from: origin)
        }
    }
}
