public struct MemoryStream: ~Copyable {
    /// Backing storage. `storage.count` is the capacity: the whole buffer is
    /// initialized (with zeros), and `byteCount` tracks the written extent.
    var storage: UniqueArray<UInt8>

    let expandable: Bool

    /// Current read/write cursor.
    public internal(set) var position = 0

    /// Number of bytes written to the stream, i.e. the extent of the data.
    public internal(set) var byteCount = 0

    public var capacity: Int {
        storage.count
    }

    /// Number of bytes that can still be written at the current position.
    public var available: Int {
        capacity - position
    }

    /// Number of bytes left to read at the current position.
    public var remain: Int {
        max(0, byteCount - position)
    }

    /// `true` when the cursor is at or past the end of the written data.
    public var isEOF: Bool {
        position >= byteCount
    }

    /// The written data.
    public var span: Span<UInt8> {
        @_lifetime(borrow self)
        borrowing get {
            storage.span.extracting(first: byteCount)
        }
    }

    /// Expandable stream with reserved capacity
    public init(reservingCapacity capacity: Int = 0) {
        precondition(capacity >= 0, "capacity must not be negative")
        self.expandable = true
        self.storage = UniqueArray(repeating: 0, count: capacity)
    }

    /// Non-resizable stream
    public init(capacity: Int) {
        precondition(capacity >= 0, "capacity must not be negative")
        self.expandable = false
        self.storage = UniqueArray(repeating: 0, count: capacity)
    }

    /// Zeroes the gap between the end of the written data and the current
    /// position, so that writing past the written data leaves no garbage.
    ///
    /// The gap can only be non-empty after seeking forward past `byteCount`.
    /// Storage is zero-initialized and growth re-zeroes the new tail, so
    /// today the bytes there are already zero and this loop is a defensive
    /// no-op. It is kept as the enforcement point for that invariant.
    @inline(always)
    mutating func zeroFillGap() {
        guard position > byteCount else {
            return
        }
        for index in byteCount..<position {
            storage[index] = 0
        }
    }
}

extension MemoryStream: InputStream {
    public mutating func read(
        to buffer: inout MutableSpan<UInt8>
    ) throws -> Int {
        let count = min(buffer.count, remain)
        guard count > 0 else {
            return 0
        }
        buffer.updateSubrange(
            0..<count,
            copying: span.extracting(position..<(position + count)))
        position += count
        return count
    }
}

extension MemoryStream: OutputStream {
    public mutating func write(
        _ buffer: Span<UInt8>
    ) throws -> Int {
        if buffer.count > available && expandable {
            try reallocate(reserving: buffer.count)
        }
        let written = min(buffer.count, available)
        guard written > 0 else {
            return 0
        }
        zeroFillGap()
        storage.replaceSubrange(
            position..<(position + written),
            copying: buffer.extracting(first: written))
        position += written
        byteCount = max(byteCount, position)
        return written
    }

    mutating func reallocate(reserving additionalByteCount: Int) throws {
        let capacity = try nextSize(reserving: additionalByteCount)
        var storage = UniqueArray<UInt8>(minimumCapacity: capacity)
        storage.append(copying: self.storage.span.extracting(first: byteCount))
        storage.edit { output in
            output.append(repeating: 0, count: capacity - byteCount)
        }
        self.storage = storage
    }

    fileprivate func nextSize(reserving additionalByteCount: Int) throws -> Int {
        let (needed, neededOverflow) =
            position.addingReportingOverflow(additionalByteCount)
        guard !neededOverflow else {
            throw StreamError.notEnoughSpace
        }
        var size = max(256, capacity)
        while size < needed {
            let (next, growthOverflow) = size.multipliedReportingOverflow(by: 2)
            guard !growthOverflow else {
                throw StreamError.notEnoughSpace
            }
            size = next
        }
        return size
    }
}

extension MemoryStream: Seekable {
    public mutating func seek(to offset: Int, from origin: SeekOrigin) throws {
        let target: Int
        switch origin {
        case .begin:
            target = offset
        case .current:
            let (value, overflow) = position.addingReportingOverflow(offset)
            guard !overflow else {
                throw StreamError.invalidSeekOffset
            }
            target = value
        case .end:
            let (value, overflow) = byteCount.addingReportingOverflow(offset)
            guard !overflow else {
                throw StreamError.invalidSeekOffset
            }
            target = value
        }

        switch target {
        case 0...capacity: position = target
        default: throw StreamError.invalidSeekOffset
        }
    }
}
