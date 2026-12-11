public final class BufferedInputStream<BaseStream: InputStream> {
    public let baseStream: BaseStream

    /// Backing storage: `storage.count` is the allocated capacity.
    @usableFromInline
    var storage: UniqueArray<UInt8>

    /// Index of the first buffered byte.
    @usableFromInline
    var readIndex: Int

    /// Index one past the last buffered byte.
    @usableFromInline
    var writeIndex: Int

    var expandable: Bool

    public var allocated: Int {
        storage.count
    }

    @usableFromInline
    func advanceReadPosition(by count: Int) {
        precondition(count >= 0)
        precondition(count <= buffered)
        guard readIndex + count < writeIndex else {
            clear()
            return
        }
        readIndex += count
    }

    @usableFromInline
    func advanceWritePosition(by count: Int) {
        writeIndex += count
    }

    public var buffered: Int {
        @inline(always) get {
            writeIndex - readIndex
        }
    }

    public var used: Int {
        @inline(always) get {
            writeIndex
        }
    }

    public init(
        baseStream: BaseStream,
        capacity: Int = 256,
        expandable: Bool = true
    ) {
        precondition(capacity > 0, "capacity must be > 0")

        self.baseStream = baseStream
        self.storage = UniqueArray(repeating: 0, count: capacity)
        self.readIndex = 0
        self.writeIndex = 0
        self.expandable = expandable
    }

    public func clear() {
        readIndex = 0
        writeIndex = 0
    }

    func shift() {
        let count = buffered
        var span = storage.mutableSpan
        span.withUnsafeMutableBytes { bytes in
            bytes.baseAddress!.copyMemory(
                from: bytes.baseAddress!.advanced(by: readIndex),
                byteCount: count)
        }
        readIndex = 0
        writeIndex = count
    }

    func reallocate(byteCount: Int) {
        let count = buffered
        var storage = UniqueArray<UInt8>(minimumCapacity: byteCount)
        storage.append(copying: self.storage.span.extracting(readIndex..<writeIndex))
        storage.edit { output in
            output.append(repeating: 0, count: byteCount - count)
        }
        self.storage = storage
        readIndex = 0
        writeIndex = count
    }
}

extension BufferedInputStream: InputStream {
    public func read(
        to buffer: inout MutableSpan<UInt8>
    ) async throws -> Int {
        let byteCount = buffer.count
        guard byteCount > 0 else { return 0 }

        switch buffered - byteCount {

        // we have buffered more than requested
        case 0...:
            let source = storage.span
            buffer.updateAll(
                copying: source.extracting(readIndex..<(readIndex + byteCount)))
            advanceReadPosition(by: byteCount)
            return byteCount

        // we don't have enough data and can buffer the rest after read
        case -(allocated-1)..<0:
            let flushed = buffered
            _flush(to: &buffer)
            var storageSpan = storage.mutableSpan
            let read = try await baseStream.read(to: &storageSpan)
            writeIndex = read
            let remain = min(buffered, byteCount - flushed)
            _copyBuffered(to: &buffer, at: flushed, count: remain)
            advanceReadPosition(by: remain)
            return flushed + remain

        // requested more than we can buffer, read directly into the buffer
        default:
            guard buffered > 0 else {
                return try await baseStream.read(to: &buffer)
            }
            let flushed = buffered
            _flush(to: &buffer)
            var rest = buffer._mutatingExtracting(droppingFirst: flushed)
            let read = try await baseStream.read(to: &rest)
            return flushed + read
        }
    }

    @inline(always)
    private func _flush(to buffer: inout MutableSpan<UInt8>) {
        let source = storage.span
        buffer.updateSubrange(
            0..<buffered,
            copying: source.extracting(readIndex..<writeIndex))
        clear()
    }

    @inline(always)
    private func _copyBuffered(
        to buffer: inout MutableSpan<UInt8>,
        at offset: Int,
        count: Int
    ) {
        guard count > 0 else { return }
        let source = storage.span
        buffer.updateSubrange(
            offset..<(offset + count),
            copying: source.extracting(0..<count))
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
