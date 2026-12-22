import UniqueString

import ASCII

extension MemoryStream: StreamReader {
    mutating func ensure(count: Int) throws {
        guard count >= 0 else {
            throw StreamError.invalidArgument
        }
        guard remain >= count else {
            throw StreamError.insufficientData
        }
    }

    mutating func advance(by count: Int) {
        position += count
    }

    public mutating func peek() throws -> UInt8 {
        try ensure(count: 1)
        return storage[position]
    }

    public mutating func peek<T: ~Copyable>(
        count: Int,
        body: (Span<UInt8>) throws -> T
    ) throws -> T {
        try ensure(count: count)
        return try body(span.extracting(position..<(position + count)))
    }

    public mutating func read(_ type: UInt8.Type) throws -> UInt8 {
        try ensure(count: 1)
        defer { advance(by: 1) }
        return storage[position]
    }

    public mutating func read<T: FixedWidthInteger>(_ type: T.Type) throws -> T {
        let count = MemoryLayout<T>.size
        try ensure(count: count)
        defer { advance(by: count) }
        return storage.span.extracting(position..<(position + count))
            .withUnsafeBufferPointer { buffer in
                UnsafeRawPointer(buffer.baseAddress!)
                    .loadUnaligned(as: T.self)
                    .bigEndian
            }
    }

    public mutating func read<T: ~Copyable>(
        count: Int,
        body: (Span<UInt8>) throws -> T
    ) throws -> T {
        try ensure(count: count)
        let result = try body(span.extracting(position..<(position + count)))
        advance(by: count)
        return result
    }

    public mutating func read<T: ~Copyable>(
        mode: PredicateMode,
        while predicate: (UInt8) -> Bool,
        body: (Span<UInt8>) throws -> T
    ) throws -> T {
        let end = remain
        var read = 0
        while true {
            if read >= end {
                if mode == .untilEnd { break }
                throw StreamError.insufficientData
            }
            if !predicate(storage[position + read]) {
                break
            }
            read += 1
        }
        let result = try body(span.extracting(position..<(position + read)))
        advance(by: read)
        return result
    }

    public mutating func consume(count: Int) throws {
        try ensure(count: count)
        advance(by: count)
    }

    public mutating func consume(_ byte: UInt8) throws -> Bool {
        try ensure(count: 1)
        guard storage[position] == byte else {
            return false
        }
        advance(by: 1)
        return true
    }

    public mutating func consume(
        mode: PredicateMode,
        while predicate: (UInt8) -> Bool
    ) throws {
        while true {
            if remain == 0 {
                if mode == .untilEnd { break }
                throw StreamError.insufficientData
            }
            if !predicate(storage[position]) {
                break
            }
            advance(by: 1)
        }
    }

    public mutating func cache(count: Int) throws -> Bool {
        guard count >= 0 else {
            throw StreamError.invalidArgument
        }
        return remain >= count
    }
}

// Sync StreamReader extension overrides

extension MemoryStream {
    @inlinable
    @inline(always)
    public mutating func read<T: ~Copyable>(
        until byte: UInt8,
        body: (Span<UInt8>) throws -> T
    ) throws -> T {
        return try read(
            mode: .strict,
            while: { $0 != byte },
            body: body)
    }

    @inlinable
    @inline(always)
    public mutating func readUntilEnd<T: ~Copyable>(
        body: (Span<UInt8>) throws -> T
    ) throws -> T {
        return try read(
            mode: .untilEnd,
            while: { _ in true },
            body: body)
    }

    public mutating func consume(until byte: UInt8) throws {
        try consume(mode: .strict, while: { $0 != byte })
    }

    @inlinable
    public mutating func consume<T>(sequence bytes: T) throws -> Bool
    where T: Collection, T.Element == UInt8
    {
        guard try cache(count: bytes.count) else {
            throw StreamError.insufficientData
        }
        guard try next(is: bytes) else {
            return false
        }
        try consume(count: bytes.count)
        return true
    }

    @inlinable
    public mutating func consume(set: Set<UInt8>) throws {
        try consume(while: set.contains)
    }

    @inlinable
    public mutating func next<T: Collection>(is elements: T) throws -> Bool
    where T.Element == UInt8
    {
        return try peek(count: elements.count) { bytes in
            guard bytes.count == elements.count else { return false }
            var index = elements.startIndex
            for offset in 0..<bytes.count {
                guard bytes[offset] == elements[index] else { return false }
                index = elements.index(after: index)
            }
            return true
        }
    }
}

// MARK: untilEnd = true by default

extension MemoryStream {
    @inlinable
    @inline(always)
    public mutating func read<T: ~Copyable>(
        while predicate: (UInt8) -> Bool,
        body: (Span<UInt8>) throws -> T
    ) throws -> T {
        try read(mode: .untilEnd, while: predicate, body: body)
    }

    @inlinable
    @inline(always)
    public mutating func consume(while predicate: (UInt8) -> Bool) throws {
        try consume(mode: .untilEnd, while: predicate)
    }
}

// MARK: UniqueArray

extension MemoryStream {
    public mutating func read(until byte: UInt8) throws -> UniqueArray<UInt8> {
        try read(until: byte, body: { UniqueArray(copying: $0) })
    }

    @inlinable
    public mutating func read(count: Int) throws -> UniqueArray<UInt8> {
        try read(count: count, body: { UniqueArray(copying: $0) })
    }

    @inlinable
    public mutating func read(
        mode: PredicateMode = .untilEnd,
        while predicate: (UInt8) -> Bool
    ) throws -> UniqueArray<UInt8> {
        try read(mode: mode, while: predicate, body: { UniqueArray(copying: $0) })
    }
}

// MARK: read line

extension MemoryStream {
    @inlinable
    public mutating func readLine<T: ~Copyable>(
        body: (Span<UInt8>) throws -> T
    ) throws -> T? {
        var byteCount = 0
        let result = try read(
            mode: .untilEnd,
            while: { $0 != .cr && $0 != .lf }
        ) { buffer in
            byteCount = buffer.count
            return try body(buffer)
        }

        guard remain > 0 else {
            // End of stream, no line terminator left.
            guard byteCount == 0 else { return consume result }
            return nil
        }

        let next = try peek()
        if next == .cr {
            _ = try consume(.cr)
            if remain > 0, try peek() == .lf {
                _ = try consume(.lf)
            }
        } else if next == .lf {
            _ = try consume(.lf)
        }
        return result
    }

    @inlinable
    public mutating func readLine() throws -> UniqueString? {
        try readLine { bytes in
            UniqueString(decoding: bytes)
        }
    }
}
