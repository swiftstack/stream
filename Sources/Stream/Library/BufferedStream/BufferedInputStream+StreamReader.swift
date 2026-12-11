extension BufferedInputStream: StreamReader {
    public func cache(count: Int) async throws -> Bool {
        if count > buffered {
            try ensure(count: count)
            while buffered < count, try await feed() {}
        }
        return buffered >= count
    }

    public func peek() async throws -> UInt8 {
        guard try await cache(count: 1) else {
            throw StreamError.insufficientData
        }
        return storage[readIndex]
    }

    public func peek<T: ~Copyable>(
        count: Int,
        body: (Span<UInt8>) throws -> T
    ) async throws -> T {
        if count > buffered {
            try ensure(count: count)
            while buffered < count, try await feed() {}
            guard buffered >= count else {
                throw StreamError.insufficientData
            }
        }
        return try body(storage.span.extracting(readIndex..<(readIndex + count)))
    }
}

extension BufferedInputStream {
    // optimized version of read<T: FixedWidthInteger>()
    @inlinable // TODO: benchmark @inlinable
    public func read(_ type: UInt8.Type) async throws -> UInt8 {
        if buffered == 0 {
            guard try await feed() else {
                throw StreamError.insufficientData
            }
        }
        let byte = storage[readIndex]
        advanceReadPosition(by: 1)
        return byte
    }

    @inlinable
    public func read<T: FixedWidthInteger>(_ type: T.Type) async throws -> T {
        return try await read(count: MemoryLayout<T>.size) { bytes in
            var result: T = 0
            for index in 0..<bytes.count {
                result = result &<< 8 | T(bytes[index])
            }
            return result
        }
    }

    @inlinable
    public func read<T: ~Copyable>(
        count: Int,
        body: (Span<UInt8>) throws -> T
    ) async throws -> T {
        if count > buffered {
            if count > allocated {
                try ensure(count: count)
            } else {
                try ensure(count: count - buffered)
            }

            while buffered < count, try await feed() {}

            guard count <= buffered else {
                throw StreamError.insufficientData
            }
        }
        let start = readIndex
        advanceReadPosition(by: count)
        return try body(storage.span.extracting(start..<(start + count)))
    }

    @inlinable
    public func read<T: ~Copyable>(
        mode: PredicateMode,
        while predicate: (UInt8) -> Bool,
        body: (Span<UInt8>) throws -> T
    ) async throws -> T {
        var read = 0
        while true {
            if read == buffered {
                try ensure(count: 1)
                guard try await feed() else {
                    if mode == .untilEnd { break }
                    throw StreamError.insufficientData
                }
            }
            if !predicate(storage[readIndex + read]) {
                break
            }
            read += 1
        }

        let start = readIndex
        advanceReadPosition(by: read)
        return try body(storage.span.extracting(start..<(start + read)))
    }
}

extension BufferedInputStream {
    public func consume(count: Int) async throws {
        guard buffered < count else {
            advanceReadPosition(by: count)
            return
        }

        var rest = count - buffered
        clear()

        if rest > allocated && expandable {
            reallocate(byteCount: rest)
        }

        var read = 0
        while rest > 0 {
            var span = storage.mutableSpan
            read = try await baseStream.read(to: &span)
            guard read > 0 else {
                throw StreamError.insufficientData
            }
            rest -= read
        }
        writeIndex = read
        advanceReadPosition(by: read + rest)
    }

    public func consume(_ byte: UInt8) async throws -> Bool {
        if buffered == 0 {
            guard try await feed() else {
                throw StreamError.insufficientData
            }
        }

        guard storage[readIndex] == byte else {
            return false
        }
        advanceReadPosition(by: 1)
        return true
    }

    @inlinable
    public func consume(
        mode: PredicateMode,
        while predicate: (UInt8) -> Bool
    ) async throws {
        while true {
            if buffered == 0 {
                guard try await feed() else {
                    if mode == .untilEnd { return }
                    throw StreamError.insufficientData
                }
            }
            if !predicate(storage[readIndex]) {
                return
            }
            advanceReadPosition(by: 1)
        }
    }
}

extension BufferedInputStream {
    @usableFromInline
    func feed() async throws -> Bool {
        guard used < allocated else {
            throw StreamError.notEnoughSpace
        }
        var full = storage.mutableSpan
        var tail = full._mutatingExtracting(droppingFirst: writeIndex)
        let count = try await baseStream.read(to: &tail)
        guard count > 0 else {
            return false
        }
        advanceWritePosition(by: count)
        return true
    }

    @usableFromInline
    func ensure(count requested: Int) throws {
        guard used + requested > allocated else {
            return
        }

        switch expandable {
        case false:
            guard buffered + requested <= allocated else {
                throw StreamError.notEnoughSpace
            }
            shift()
        case true where buffered + requested <= allocated / 2:
            shift()
        default:
            reallocate(byteCount: (buffered + requested) * 2)
        }
    }
}
