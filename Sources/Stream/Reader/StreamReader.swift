import ASCII
import UniqueString

/// How `read(while:)` treats the end of the stream.
public enum PredicateMode {
    /// Throw `StreamError.insufficientData` instead of stopping at EOF.
    case strict
    /// Stop at EOF and return what was read.
    case untilEnd
}

/// Typed reading over a byte stream.
///
/// - `read<T: FixedWidthInteger>` is big-endian (network byte order),
///   matching `StreamWriter`.
/// - Methods taking a `body` call it with a borrowed span *before* the read
///   position advances: if `body` throws, the position does not move.
/// - `peek` never advances; `read(count:)` and `consume(count:)` throw
///   `StreamError.insufficientData` when fewer bytes are available.
/// - `cache(count:)` returns `false` when fewer than `count` bytes can be
///   buffered.
public protocol StreamReader: ~Copyable {
    mutating func cache(count: Int) async throws -> Bool

    mutating func peek() async throws -> UInt8

    mutating func peek<T: ~Copyable>(
        count: Int,
        body: (Span<UInt8>) throws -> T
    ) async throws -> T

    mutating func read<T: FixedWidthInteger>(_ type: T.Type) async throws -> T

    mutating func read<T: ~Copyable>(
        count: Int,
        body: (Span<UInt8>) throws -> T
    ) async throws -> T

    mutating func read<T: ~Copyable>(
        mode: PredicateMode,
        while predicate: (UInt8) -> Bool,
        body: (Span<UInt8>) throws -> T
    ) async throws -> T

    mutating func consume(count: Int) async throws

    mutating func consume(_ byte: UInt8) async throws -> Bool

    mutating func consume(
        mode: PredicateMode,
        while predicate: (UInt8) -> Bool
    ) async throws
}

extension StreamReader where Self: ~Copyable {
    @inlinable
    @inline(always)
    public mutating func read<T: ~Copyable>(
        until byte: UInt8,
        body: (Span<UInt8>) throws -> T
    ) async throws -> T {
        return try await read(
            mode: .strict,
            while: { $0 != byte },
            body: body)
    }

    @inlinable
    @inline(always)
    public mutating func readUntilEnd<T: ~Copyable>(
        body: (Span<UInt8>) throws -> T
    ) async throws -> T {
        return try await read(
            mode: .untilEnd,
            while: { _ in true },
            body: body)
    }

    public mutating func consume(until byte: UInt8) async throws {
        try await consume(mode: .strict, while: { $0 != byte })
    }

    @inlinable
    public mutating func consume(sequence bytes: Span<UInt8>) async throws -> Bool {
        guard try await cache(count: bytes.count) else {
            throw StreamError.insufficientData
        }
        guard try await next(is: bytes) else {
            return false
        }
        try await consume(count: bytes.count)
        return true
    }

    @inlinable
    public mutating func consume<T>(sequence bytes: T) async throws -> Bool
        where T: Collection, T.Element == UInt8
    {
        guard try await cache(count: bytes.count) else {
            throw StreamError.insufficientData
        }
        guard try await next(is: bytes) else {
            return false
        }
        try await consume(count: bytes.count)
        return true
    }

    @inlinable
    public mutating func consume(set: Set<UInt8>) async throws {
        try await consume(while: set.contains)
    }

    @inlinable
    public mutating func next(is elements: Span<UInt8>) async throws -> Bool {
        try await peek(count: elements.count) { bytes in
            guard bytes.count == elements.count else { return false }
            return bytes.withUnsafeBufferPointer { lhs in
                elements.withUnsafeBufferPointer { rhs in
                    lhs.elementsEqual(rhs)
                }
            }
        }
    }

    @inlinable
    public mutating func next<T: Collection>(is elements: T) async throws -> Bool
        where T.Element == UInt8
    {
        return try await peek(count: elements.count) { bytes in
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

extension StreamReader where Self: ~Copyable {
    @inlinable
    @inline(always)
    public mutating func read<T: ~Copyable>(
        while predicate: (UInt8) -> Bool,
        body: (Span<UInt8>) throws -> T
    ) async throws -> T {
        try await read(mode: .untilEnd, while: predicate, body: body)
    }

    @inlinable
    @inline(always)
    public mutating func consume(while predicate: (UInt8) -> Bool) async throws {
        try await consume(mode: .untilEnd, while: predicate)
    }
}

// MARK: UniqueArray

extension StreamReader where Self: ~Copyable {
    public mutating func read(until byte: UInt8) async throws -> UniqueArray<UInt8> {
        try await read(until: byte, body: { UniqueArray(copying: $0) })
    }

    @inlinable
    public mutating func read(count: Int) async throws -> UniqueArray<UInt8> {
        try await read(count: count, body: { UniqueArray(copying: $0) })
    }

    @inlinable
    public mutating func read(
        mode: PredicateMode = .untilEnd,
        while predicate: (UInt8) -> Bool
    ) async throws -> UniqueArray<UInt8> {
        try await read(mode: mode, while: predicate, body: { UniqueArray(copying: $0) })
    }
}

// MARK: read line

extension StreamReader where Self: ~Copyable {
    @inlinable
    public mutating func readLine<T: ~Copyable>(
        body: (Span<UInt8>) throws -> T
    ) async throws -> T? {
        var byteCount = 0
        let result = try await read(
            mode: .untilEnd,
            while: { $0 != .cr && $0 != .lf }
        ) { buffer in
            byteCount = buffer.count
            return try body(buffer)
        }

        do {
            let next = try await peek()
            if next == .cr {
                _ = try await consume(.cr)
                do {
                    _ = try await consume(.lf)
                } catch StreamError.insufficientData {
                    // CR at the end of the stream.
                }
            } else if next == .lf {
                _ = try await consume(.lf)
            }
        } catch StreamError.insufficientData {
            // End of stream, no line terminator left.
            guard byteCount == 0 else { return consume result }
            return nil
        }
        return result
    }

    @inlinable
    public mutating func readLine() async throws -> UniqueString? {
        try await readLine { bytes in
            UniqueString(decoding: bytes)
        }
    }
}

extension Span {
    /// Copies the elements into an array.
    @inlinable
    internal func copiedArray() -> [Element] where Element: Copyable {
        var result: [Element] = []
        result.reserveCapacity(count)
        for index in 0..<count {
            result.append(self[index])
        }
        return result
    }
}
