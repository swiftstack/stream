/// Buffering state shared by `BufferedInputStream` and `BufferedStream`.
///
/// The buffer does not own the base stream: every operation that has to
/// touch it takes it `inout`. This lets one base stream be shared by the
/// input and output halves of `BufferedStream` while each half keeps its own
/// buffer.
@usableFromInline
struct InputBuffer: ~Copyable {
    /// Backing storage: `storage.count` is the allocated capacity.
    @usableFromInline
    var storage: UniqueArray<UInt8>

    /// Index of the first buffered byte.
    @usableFromInline
    var readIndex: Int

    /// Index one past the last buffered byte.
    @usableFromInline
    var writeIndex: Int

    @usableFromInline
    var expandable: Bool

    @usableFromInline
    var allocated: Int {
        storage.count
    }

    @usableFromInline
    var buffered: Int {
        writeIndex - readIndex
    }

    @usableFromInline
    var used: Int {
        writeIndex
    }

    @usableFromInline
    init(capacity: Int, expandable: Bool) {
        precondition(capacity > 0, "capacity must be > 0")
        self.storage = UniqueArray(repeating: 0, count: capacity)
        self.readIndex = 0
        self.writeIndex = 0
        self.expandable = expandable
    }

    @usableFromInline
    mutating func clear() {
        readIndex = 0
        writeIndex = 0
    }

    @usableFromInline
    mutating func advanceReadPosition(by count: Int) {
        precondition(count >= 0)
        precondition(count <= buffered)
        guard readIndex + count < writeIndex else {
            clear()
            return
        }
        readIndex += count
    }

    @usableFromInline
    mutating func advanceWritePosition(by count: Int) {
        writeIndex += count
    }

    @usableFromInline
    mutating func shift() {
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

    @usableFromInline
    mutating func reallocate(byteCount: Int) {
        precondition(byteCount >= buffered)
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

    @usableFromInline
    mutating func ensure(count requested: Int) throws {
        guard requested >= 0 else {
            throw StreamError.invalidArgument
        }
        let (needed, neededOverflow) = used.addingReportingOverflow(requested)
        guard !neededOverflow else {
            throw StreamError.notEnoughSpace
        }
        guard needed > allocated else {
            return
        }

        let (combined, combinedOverflow) =
            buffered.addingReportingOverflow(requested)
        switch expandable {
        case false:
            guard !combinedOverflow, combined <= allocated else {
                throw StreamError.notEnoughSpace
            }
            shift()
        case true where !combinedOverflow && combined <= allocated / 2:
            shift()
        default:
            guard !combinedOverflow else {
                throw StreamError.notEnoughSpace
            }
            let (newCapacity, capacityOverflow) =
                combined.multipliedReportingOverflow(by: 2)
            guard !capacityOverflow else {
                throw StreamError.notEnoughSpace
            }
            reallocate(byteCount: newCapacity)
        }
    }
}

// MARK: base stream access

extension InputBuffer {
    @usableFromInline
    mutating func read<Base: ~Copyable & InputStream>(
        to buffer: inout MutableSpan<UInt8>,
        from base: inout Base
    ) async throws -> Int {
        let byteCount = buffer.count
        guard byteCount > 0 else { return 0 }

        switch buffered - byteCount {

        // we have buffered more than requested
        case 0...:
            buffer.updateAll(
                copying: storage.span.extracting(readIndex..<(readIndex + byteCount)))
            advanceReadPosition(by: byteCount)
            return byteCount

        // we don't have enough data and can buffer the rest after read
        case -(allocated-1)..<0:
            let flushed = buffered
            buffer.updateSubrange(
                0..<flushed,
                copying: storage.span.extracting(readIndex..<writeIndex))
            if readIndex > 0 {
                shift()
            }
            var storageSpan = storage.mutableSpan
            var tail = storageSpan._mutatingExtracting(droppingFirst: flushed)
            let read = try await base.read(to: &tail)
            precondition(
                read >= 0 && read <= tail.count,
                "InputStream.read returned an invalid byte count")
            writeIndex = flushed + read
            let remain = min(read, byteCount - flushed)
            if remain > 0 {
                buffer.updateSubrange(
                    flushed..<(flushed + remain),
                    copying: storage.span.extracting(
                        flushed..<(flushed + remain)))
            }
            advanceReadPosition(by: flushed + remain)
            return flushed + remain

        // requested more than we can buffer, read directly into the buffer
        default:
            guard buffered > 0 else {
                return try await base.read(to: &buffer)
            }
            let flushed = buffered
            buffer.updateSubrange(
                0..<flushed,
                copying: storage.span.extracting(readIndex..<writeIndex))
            var rest = buffer._mutatingExtracting(droppingFirst: flushed)
            let read = try await base.read(to: &rest)
            precondition(
                read >= 0 && read <= rest.count,
                "InputStream.read returned an invalid byte count")
            advanceReadPosition(by: flushed)
            return flushed + read
        }
    }

    @usableFromInline
    mutating func feed<Base: ~Copyable & InputStream>(
        from base: inout Base
    ) async throws -> Bool {
        guard used < allocated else {
            throw StreamError.notEnoughSpace
        }
        var full = storage.mutableSpan
        var tail = full._mutatingExtracting(droppingFirst: writeIndex)
        let count = try await base.read(to: &tail)
        precondition(
            count >= 0 && count <= tail.count,
            "InputStream.read returned an invalid byte count")
        guard count > 0 else {
            return false
        }
        advanceWritePosition(by: count)
        return true
    }

    @usableFromInline
    mutating func consume<Base: ~Copyable & InputStream>(
        count: Int,
        from base: inout Base
    ) async throws {
        guard count >= 0 else {
            throw StreamError.invalidArgument
        }
        guard buffered < count else {
            advanceReadPosition(by: count)
            return
        }

        var rest = count - buffered

        // First try to append what is missing after the buffered bytes. If
        // the base read fails, the already buffered bytes remain available,
        // and if it returns enough, the overshoot stays buffered too.
        let bufferedCount = buffered
        if bufferedCount > 0, bufferedCount < allocated {
            if readIndex > 0 {
                shift()
            }
            let read: Int
            do {
                var full = storage.mutableSpan
                var tail = full._mutatingExtracting(droppingFirst: bufferedCount)
                read = try await base.read(to: &tail)
            }
            precondition(
                read >= 0 && read <= allocated - bufferedCount,
                "InputStream.read returned an invalid byte count")
            guard read > 0 else {
                throw StreamError.insufficientData
            }
            if read >= rest {
                advanceReadPosition(by: count)
                return
            }
            rest -= read
            clear()
        } else {
            clear()
        }

        // Discard the rest in buffer-sized pieces; the last read may return
        // more than requested, and those bytes stay in the buffer.
        var read = 0
        while rest > 0 {
            var span = storage.mutableSpan
            read = try await base.read(to: &span)
            precondition(
                read >= 0 && read <= span.count,
                "InputStream.read returned an invalid byte count")
            guard read > 0 else {
                throw StreamError.insufficientData
            }
            rest -= read
        }
        writeIndex = read
        advanceReadPosition(by: read + rest)
    }

}

// MARK: StreamReader

extension InputBuffer {
    @usableFromInline
    mutating func cache<Base: ~Copyable & InputStream>(
        count: Int,
        from base: inout Base
    ) async throws -> Bool {
        guard count >= 0 else {
            throw StreamError.invalidArgument
        }
        if count > buffered {
            try ensure(count: count)
            while buffered < count, try await feed(from: &base) {}
        }
        return buffered >= count
    }

    @usableFromInline
    mutating func peek<Base: ~Copyable & InputStream>(
        from base: inout Base
    ) async throws -> UInt8 {
        guard try await cache(count: 1, from: &base) else {
            throw StreamError.insufficientData
        }
        return storage[readIndex]
    }

    @usableFromInline
    mutating func peek<Base: ~Copyable & InputStream, T: ~Copyable>(
        count: Int,
        body: (Span<UInt8>) throws -> T,
        from base: inout Base
    ) async throws -> T {
        guard count >= 0 else {
            throw StreamError.invalidArgument
        }
        if count > buffered {
            try ensure(count: count)
            while buffered < count, try await feed(from: &base) {}
            guard buffered >= count else {
                throw StreamError.insufficientData
            }
        }
        return try body(storage.span.extracting(readIndex..<(readIndex + count)))
    }

    @usableFromInline
    mutating func read<Base: ~Copyable & InputStream>(
        _ type: UInt8.Type,
        from base: inout Base
    ) async throws -> UInt8 {
        if buffered == 0 {
            guard try await feed(from: &base) else {
                throw StreamError.insufficientData
            }
        }
        let byte = storage[readIndex]
        advanceReadPosition(by: 1)
        return byte
    }

    @usableFromInline
    mutating func read<Base: ~Copyable & InputStream, T: FixedWidthInteger>(
        _ type: T.Type,
        from base: inout Base
    ) async throws -> T {
        return try await read(count: MemoryLayout<T>.size, from: &base) { bytes in
            bytes.withUnsafeBufferPointer { buffer in
                UnsafeRawPointer(buffer.baseAddress!)
                    .loadUnaligned(as: T.self)
                    .bigEndian
            }
        }
    }

    @usableFromInline
    mutating func read<Base: ~Copyable & InputStream, T: ~Copyable>(
        count: Int,
        from base: inout Base,
        body: (Span<UInt8>) throws -> T
    ) async throws -> T {
        guard count >= 0 else {
            throw StreamError.invalidArgument
        }
        if count > buffered {
            if count > allocated {
                try ensure(count: count)
            } else {
                try ensure(count: count - buffered)
            }

            while buffered < count, try await feed(from: &base) {}

            guard count <= buffered else {
                throw StreamError.insufficientData
            }
        }
        let start = readIndex
        let result = try body(
            storage.span.extracting(start..<(start + count)))
        advanceReadPosition(by: count)
        return result
    }

    @usableFromInline
    mutating func read<Base: ~Copyable & InputStream, T: ~Copyable>(
        mode: PredicateMode,
        while predicate: (UInt8) -> Bool,
        from base: inout Base,
        body: (Span<UInt8>) throws -> T
    ) async throws -> T {
        var read = 0
        while true {
            if read == buffered {
                try ensure(count: 1)
                guard try await feed(from: &base) else {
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
        let result = try body(
            storage.span.extracting(start..<(start + read)))
        advanceReadPosition(by: read)
        return result
    }

    @usableFromInline
    mutating func consume<Base: ~Copyable & InputStream>(
        _ byte: UInt8,
        from base: inout Base
    ) async throws -> Bool {
        if buffered == 0 {
            guard try await feed(from: &base) else {
                throw StreamError.insufficientData
            }
        }

        guard storage[readIndex] == byte else {
            return false
        }
        advanceReadPosition(by: 1)
        return true
    }

    @usableFromInline
    mutating func consume<Base: ~Copyable & InputStream>(
        mode: PredicateMode,
        while predicate: (UInt8) -> Bool,
        from base: inout Base
    ) async throws {
        while true {
            if buffered == 0 {
                guard try await feed(from: &base) else {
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
