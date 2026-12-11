public final class BufferedOutputStream<BaseStream: OutputStream> {
    public let baseStream: BaseStream

    /// Backing storage: `storage.count` is the allocated capacity.
    var storage: UniqueArray<UInt8>

    public internal(set) var buffered: Int

    public var allocated: Int {
        storage.count
    }

    var available: Int {
        allocated - buffered
    }

    public init(baseStream: BaseStream, capacity: Int = 256) {
        precondition(capacity > 0, "capacity must be > 0")

        self.baseStream = baseStream
        self.storage = UniqueArray(repeating: 0, count: capacity)
        self.buffered = 0
    }
}

extension BufferedOutputStream: OutputStream {
    public func write(
        from buffer: Span<UInt8>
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
                try await flush()
            }
            return byteCount

        // the buffer is full, copy as much as we can, flush, buffer the rest
        case -(allocated-1)..<0:
            let count = available
            storage.replaceSubrange(
                buffered..<allocated,
                copying: buffer.extracting(first: count))
            buffered = allocated
            try await flush()
            let rest = buffer.extracting(droppingFirst: count)
            storage.replaceSubrange(0..<rest.count, copying: rest)
            buffered = rest.count
            return byteCount

        // we can't buffer the bytes, pass it directly into baseStream
        default:
            if buffered > 0 {
                try await flush()
            }
            return try await baseStream.write(from: buffer)
        }
    }

    public func flush() async throws {
        var total = 0
        while total < buffered {
            let bytes = storage.span.extracting(total..<buffered)
            let sent = try await baseStream.write(from: bytes)
            guard sent > 0 else {
                throw StreamError.notEnoughSpace
            }
            total += sent
        }
        buffered = 0
    }
}
