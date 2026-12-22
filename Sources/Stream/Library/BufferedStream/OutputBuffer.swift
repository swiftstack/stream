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
        var sentTotal = 0
        do {
            while sentTotal < buffered {
                let remaining = buffered - sentTotal
                let bytes = storage.span.extracting(sentTotal..<buffered)
                let sent = try await base.write(bytes)
                guard sent > 0 else {
                    throw StreamError.writeFailed
                }
                precondition(
                    sent <= remaining,
                    "OutputStream.write returned more bytes than requested")
                sentTotal += sent
            }
        } catch {
            removeFirst(sentTotal)
            throw error
        }
        buffered = 0
    }

    @usableFromInline
    mutating func removeFirst(_ count: Int) {
        guard count > 0 else { return }
        let remaining = buffered - count
        if remaining > 0 {
            var span = storage.mutableSpan
            span.withUnsafeMutableBytes { bytes in
                bytes.baseAddress!.copyMemory(
                    from: bytes.baseAddress!.advanced(by: count),
                    byteCount: remaining)
            }
        }
        buffered = remaining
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
        var offset = 0
        while offset < byteCount {
            if available <= 0 {
                try await flush(to: &base)
            }
            let count = min(available, byteCount - offset)
            let start = buffered
            for index in 0..<count {
                let shift = (byteCount - 1 - offset - index) * 8
                storage[start + index] =
                    UInt8(truncatingIfNeeded: value >> shift)
            }
            buffered = start + count
            offset += count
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
                throw StreamError.writeFailed
            }
            precondition(
                count <= buffer.count - written,
                "OutputStream.write returned more bytes than requested")
            written += count
        }
    }
}
