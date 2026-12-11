import ASCII
import UniqueString

public enum PredicateMode {
    case strict
    case untilEnd
}

public protocol StreamReader: AnyObject {
    func cache(count: Int) async throws -> Bool

    func peek() async throws -> UInt8

    func peek<T: ~Copyable>(
        count: Int,
        body: (Span<UInt8>) throws -> T
    ) async throws -> T

    func read<T: FixedWidthInteger>(_ type: T.Type) async throws -> T

    func read<T: ~Copyable>(
        count: Int,
        body: (Span<UInt8>) throws -> T
    ) async throws -> T

    func read<T: ~Copyable>(
        mode: PredicateMode,
        while predicate: (UInt8) -> Bool,
        body: (Span<UInt8>) throws -> T
    ) async throws -> T

    func consume(count: Int) async throws

    func consume(_ byte: UInt8) async throws -> Bool

    func consume(
        mode: PredicateMode,
        while predicate: (UInt8) -> Bool
    ) async throws
}

extension StreamReader {
    @inline(always)
    public func read<T: ~Copyable>(
        until byte: UInt8,
        body: (Span<UInt8>) throws -> T
    ) async throws -> T {
        return try await read(
            mode: .strict,
            while: { $0 != byte },
            body: body)
    }

    @inline(always)
    public func readUntilEnd<T: ~Copyable>(
        body: (Span<UInt8>) throws -> T
    ) async throws -> T {
        return try await read(
            mode: .untilEnd,
            while: { _ in true },
            body: body)
    }

    public func consume(until byte: UInt8) async throws {
        try await consume(mode: .strict, while: { $0 != byte })
    }

    @inlinable
    public func consume<T>(sequence bytes: T) async throws -> Bool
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
    public func consume(set: Set<UInt8>) async throws {
        try await consume(while: set.contains)
    }

    @inlinable
    public func next<T: Collection>(is elements: T) async throws -> Bool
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

extension StreamReader {
    @inline(always)
    public func read<T: ~Copyable>(
        while predicate: (UInt8) -> Bool,
        body: (Span<UInt8>) throws -> T
    ) async throws -> T {
        try await read(mode: .untilEnd, while: predicate, body: body)
    }

    @inline(always)
    public func consume(while predicate: (UInt8) -> Bool) async throws {
        try await consume(mode: .untilEnd, while: predicate)
    }
}

// MARK: UniqueArray

extension StreamReader {
    public func read(until byte: UInt8) async throws -> UniqueArray<UInt8> {
        try await read(until: byte, body: { UniqueArray(copying: $0) })
    }

    @inlinable
    public func read(count: Int) async throws -> UniqueArray<UInt8> {
        try await read(count: count, body: { UniqueArray(copying: $0) })
    }

    @inlinable
    public func read(
        mode: PredicateMode = .untilEnd,
        while predicate: (UInt8) -> Bool
    ) async throws -> UniqueArray<UInt8> {
        try await read(mode: mode, while: predicate, body: { UniqueArray(copying: $0) })
    }
}

// MARK: read line

extension StreamReader {
    @inlinable
    public func readLine<T: ~Copyable>(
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
                _ = try? await consume(.lf)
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
    public func readLine() async throws -> UniqueString? {
        try await readLine { bytes in
            UniqueString(copying: bytes)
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
