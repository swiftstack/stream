/// Buffering state shared by `BufferedOutputStream` and `BufferedStream`.
@usableFromInline
struct OutputBuffer: ~Copyable {
    /// Backing storage: `storage.count` is the allocated capacity.
    @usableFromInline
    var storage: UniqueArray<UInt8>

    @usableFromInline
    var buffered: Int

    @usableFromInline
    var allocated: Int {
        storage.count
    }

    @usableFromInline
    var available: Int {
        allocated - buffered
    }

    @usableFromInline
    init(capacity: Int) {
        precondition(capacity > 0, "capacity must be > 0")
        self.storage = UniqueArray(repeating: 0, count: capacity)
        self.buffered = 0
    }
}

// MARK: OutputStream

extension OutputBuffer {
    @usableFromInline
    mutating func write<Base: ~Copyable & OutputStream>(
        _ buffer: Span<UInt8>,
        to base: inout Base
    ) async throws -> Int {
        let byteCount = buffer.count
        guard byteCount > 0 else { return 0 }

        switch available - byteCount {
        // the bytes fit into the buffer
        case 0...:
            var destination = storage.mutableSpan
            var tail = destination._mutatingExtracting(droppingFirst: buffered)
            tail.updateSubrange(0..<byteCount, copying: buffer)
            buffered += byteCount
            if buffered == allocated {
                try await flush(to: &base)
            }
            return byteCount

        // the buffer is full, copy as much as we can, flush, buffer the rest
        case -(allocated-1)..<0:
            let count = available
            storage.replaceSubrange(
                buffered..<allocated,
                copying: buffer.extracting(first: count))
            buffered = allocated
            try await flush(to: &base)
            let rest = buffer.extracting(droppingFirst: count)
            storage.replaceSubrange(0..<rest.count, copying: rest)
            buffered = rest.count
            return byteCount

        // we can't buffer the bytes, pass it directly into base
        default:
            if buffered > 0 {
                try await flush(to: &base)
            }
            return try await base.write(buffer)
        }
    }

    @usableFromInline
    mutating func flush<Base: ~Copyable & OutputStream>(
        to base: inout Base
    ) async throws {
        var total = 0
        while total < buffered {
            let bytes = storage.span.extracting(total..<buffered)
            let sent = try await base.write(bytes)
            guard sent > 0 else {
                throw StreamError.notEnoughSpace
            }
            total += sent
        }
        buffered = 0
    }
}

// MARK: StreamWriter

extension OutputBuffer {
    @usableFromInline
    mutating func write<Base: ~Copyable & OutputStream>(
        byte: UInt8,
        to base: inout Base
    ) async throws {
        if available <= 0 {
            try await flush(to: &base)
        }
        storage[buffered] = byte
        buffered += 1
    }

    @usableFromInline
    mutating func write<Base: ~Copyable & OutputStream, T: FixedWidthInteger>(
        value: T,
        to base: inout Base
    ) async throws {
        let byteCount = MemoryLayout<T>.size
        for offset in 0..<byteCount {
            let shift = (byteCount - 1 - offset) * 8
            try await write(byte: UInt8(truncatingIfNeeded: value >> shift), to: &base)
        }
    }

    @usableFromInline
    mutating func writeAll<Base: ~Copyable & OutputStream>(
        _ buffer: Span<UInt8>,
        to base: inout Base
    ) async throws {
        var written = 0
        while written < buffer.count {
            let count = try await write(
                buffer.extracting(droppingFirst: written), to: &base)
            guard count > 0 else {
                throw StreamError.insufficientData
            }
            written += count
        }
    }
}
