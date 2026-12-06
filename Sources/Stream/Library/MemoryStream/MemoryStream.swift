public final class MemoryStream {
    var buffer: UnsafeMutableRawBufferPointer

    let expandable: Bool

    /// Current read/write cursor.
    public internal(set) var position = 0

    /// Number of bytes written to the stream, i.e. the extent of the data.
    public internal(set) var byteCount = 0

    public var capacity: Int {
        return buffer.count
    }

    /// Number of bytes that can still be written at the current position.
    public var available: Int {
        return buffer.count - position
    }

    /// Number of bytes left to read at the current position.
    public var remain: Int {
        return max(0, byteCount - position)
    }

    /// `true` when the cursor is at or past the end of the written data.
    public var isEOF: Bool {
        return position >= byteCount
    }

    /// Expandable stream with reserved capacity
    public init(reservingCapacity capacity: Int = 0) {
        self.expandable = true
        self.buffer = UnsafeMutableRawBufferPointer
            .allocate(
                byteCount: capacity,
                alignment: MemoryLayout<UInt>.alignment
            )
    }

    /// Non-resizable stream
    public init(capacity: Int) {
        self.expandable = false
        self.buffer = UnsafeMutableRawBufferPointer
            .allocate(
                byteCount: capacity,
                alignment: MemoryLayout<UInt>.alignment
            )
    }

    deinit {
        buffer.deallocate()
    }

    public func withUnsafeBufferPointer<R>(
        _ body: (UnsafeRawBufferPointer) throws -> R
    ) rethrows -> R {
        try body(.init(rebasing: buffer[..<byteCount]))
    }

    public func withUnsafeBufferPointer<R>(
        _ body: (UnsafeRawBufferPointer) async throws -> R
    ) async rethrows -> R {
        try await body(.init(rebasing: buffer[..<byteCount]))
    }

    public func withUnsafeMutableBufferPointer<R>(
        _ body: (UnsafeMutableRawBufferPointer) throws -> R
    ) rethrows -> R {
        try body(.init(rebasing: buffer[..<byteCount]))
    }

    public func withUnsafeMutableBufferPointer<R>(
        _ body: (UnsafeMutableRawBufferPointer) async throws -> R
    ) async rethrows -> R {
        try await body(.init(rebasing: buffer[..<byteCount]))
    }

    /// Zeroes the gap between the end of the written data and the current
    /// position, so that writing past the written data leaves no garbage.
    @inline(__always)
    func zeroFillGap() {
        guard position > byteCount else {
            return
        }
        _ = buffer.baseAddress!
            .advanced(by: byteCount)
            .initializeMemory(
                as: UInt8.self,
                repeating: 0,
                count: position - byteCount)
    }
}

extension MemoryStream: InputStream {
    public func read(
        to buffer: UnsafeMutableRawPointer,
        byteCount: Int
    ) throws -> Int {
        precondition(byteCount >= 0)
        let count = min(byteCount, remain)
        guard count > 0 else {
            return 0
        }
        buffer.copyMemory(
            from: self.buffer.baseAddress!.advanced(by: position),
            byteCount: count
        )
        position += count
        return count
    }
}

extension MemoryStream: OutputStream {
    public func write(
        from buffer: UnsafeRawPointer,
        byteCount requested: Int
    ) throws -> Int {
        precondition(requested >= 0)
        if _slowPath(requested > available && expandable) {
            reallocate(reserving: requested)
        }
        let written = min(requested, available)
        guard written > 0 else {
            return 0
        }
        zeroFillGap()
        self.buffer.baseAddress!.advanced(by: position).copyMemory(
            from: buffer,
            byteCount: written
        )
        position += written
        byteCount = max(byteCount, position)
        return written
    }

    func reallocate(reserving additionalByteCount: Int) {
        let capacity = nextSize(reserving: additionalByteCount)
        let buffer = UnsafeMutableRawBufferPointer
            .allocate(
                byteCount: capacity,
                alignment: MemoryLayout<UInt>.alignment
            )
        if byteCount > 0 {
            buffer.baseAddress!.copyMemory(
                from: self.buffer.baseAddress!,
                byteCount: byteCount)
        }
        self.buffer.deallocate()
        self.buffer = buffer
    }

    fileprivate func nextSize(reserving additionalByteCount: Int) -> Int {
        var size = 256
        while (capacity + additionalByteCount) > size {
            size <<= 1
        }
        return size
    }
}

extension MemoryStream: Seekable {
    public func seek(to offset: Int, from origin: SeekOrigin) throws {
        var position: Int

        switch origin {
        case .begin: position = offset
        case .current: position = self.position + offset
        case .end: position = self.capacity + offset
        }

        switch position {
        case 0...capacity: self.position = position
        default: throw StreamError.invalidSeekOffset
        }
    }
}
