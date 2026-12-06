public class BufferedInputStream<BaseStream: InputStream> {
    public let baseStream: BaseStream

    @usableFromInline
    var storage: UnsafeMutableRawPointer
    public internal(set) var allocated: Int

    var expandable: Bool

    public private(set) var writePosition: UnsafeMutableRawPointer
    public private(set) var readPosition: UnsafeMutableRawPointer

    @usableFromInline
    func advanceReadPosition(by count: Int) {
        guard readPosition + count < writePosition else {
            clear()
            return
        }
        readPosition += count
    }

    @usableFromInline
    func advanceWritePosition(by count: Int) {
        writePosition += count
    }

    public var buffered: Int {
        @inline(__always) get {
            return readPosition.distance(to: writePosition)
        }
    }

    public var used: Int {
        @inline(__always) get {
            return storage.distance(to: writePosition)
        }
    }

    public init(
        baseStream: BaseStream,
        capacity: Int = 256,
        expandable: Bool = true
    ) {
        precondition(capacity > 0, "capacity must be > 0")

        self.baseStream = baseStream
        self.storage = UnsafeMutableRawPointer.allocate(
            byteCount: capacity,
            alignment: MemoryLayout<UInt>.alignment)
        self.allocated = capacity
        self.expandable = expandable

        self.readPosition = storage
        self.writePosition = storage
    }

    deinit {
        self.storage.deallocate()
    }

    public func clear() {
        self.readPosition = storage
        self.writePosition = storage
    }

    func shift() {
        let count = buffered
        self.storage.copyMemory(from: readPosition, byteCount: count)
        self.readPosition = storage
        self.writePosition = storage + count
    }

    func reallocate(byteCount: Int) {
        let count = buffered
        let storage = UnsafeMutableRawPointer.allocate(
            byteCount: byteCount,
            alignment: MemoryLayout<UInt>.alignment)
        storage.copyMemory(from: self.readPosition, byteCount: count)
        self.storage.deallocate()
        self.storage = storage
        self.allocated = byteCount
        self.readPosition = storage
        self.writePosition = storage + count
    }
}

extension BufferedInputStream: InputStream {
    public func read(
        to buffer: UnsafeMutableRawPointer,
        byteCount: Int
    ) async throws -> Int {
        switch buffered - byteCount {

        // we have buffered more than requested
        case 0...:
            buffer.copyMemory(from: read(byteCount), byteCount: byteCount)
            return byteCount

        // we don't have enough data and can buffer the rest after read
        case -(allocated-1)..<0:
            let flushed = flush(to: buffer, byteCount: byteCount)
            let read = try await baseStream.read(
                to: storage,
                byteCount: allocated)
            writePosition = self.storage + read
            let remain = min(buffered, byteCount - flushed)
            buffer.advanced(by: flushed)
                .copyMemory(from: self.read(remain), byteCount: remain)
            return flushed + remain

        // requested more than we can buffer, read directly into the buffer
        default:
            guard buffered > 0 else {
                return try await baseStream.read(
                    to: buffer,
                    byteCount: byteCount)
            }
            let flushed = flush(to: buffer, byteCount: byteCount)
            let read = try await baseStream.read(
                to: buffer.advanced(by: flushed),
                byteCount: byteCount - flushed)
            return flushed + read
        }
    }

    @inline(__always)
    private func read(_ count: Int) -> UnsafeMutableRawPointer {
        let pointer = readPosition
        advanceReadPosition(by: count)
        return pointer
    }

    @inline(__always)
    private func flush(
        to buffer: UnsafeMutableRawPointer,
        byteCount: Int
    ) -> Int {
        assert(byteCount > buffered)
        buffer.copyMemory(from: readPosition, byteCount: buffered)
        let flushed = buffered
        clear()
        return flushed
    }
}

extension BufferedInputStream: Seekable where BaseStream: Seekable {
    public var position: Int {
        get throws {
            try baseStream.position - buffered
        }
    }

    public func seek(to offset: Int, from origin: SeekOrigin) async throws {
        switch origin {
        case .current where offset == 0:
            return

        case .current where offset >= 0 && offset <= buffered:
            advanceReadPosition(by: offset)

        case .current where offset > buffered:
            let delta = offset - buffered
            clear()
            try await baseStream.seek(to: delta, from: .current)

        default:
            clear()
            try await baseStream.seek(to: offset, from: origin)
        }
    }
}

extension BufferedOutputStream: Seekable where BaseStream: Seekable {
    public var position: Int {
        get throws {
            try baseStream.position + buffered
        }
    }

    public func seek(to offset: Int, from origin: SeekOrigin) async throws {
        switch origin {
        case .current where offset == 0:
            return
        default:
            try await flush()
            try await baseStream.seek(to: offset, from: origin)
        }
    }
}

extension BufferedStream: Seekable where BaseStream: Seekable {
    public var position: Int {
        get throws {
            guard outputStream.buffered == 0 || inputStream.buffered == 0 else {
                throw StreamError.ambiguousPosition
            }
            return outputStream.buffered > 0 
                ? try outputStream.position 
                : try inputStream.position
        }
    }

    public func seek(to offset: Int, from origin: SeekOrigin) async throws {
        switch origin {
        case .current where offset == 0:
            return
        default:
            try await outputStream.flush()
            inputStream.clear()
            try await inputStream.baseStream.seek(to: offset, from: origin)
        }
    }
}
