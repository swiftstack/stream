extension BufferedInputStream: StreamReader where BaseStream: ~Copyable {
    public mutating func cache(count: Int) async throws -> Bool {
        try await buffer.cache(count: count, from: &baseStream)
    }

    public mutating func peek() async throws -> UInt8 {
        try await buffer.peek(from: &baseStream)
    }

    public mutating func peek<T: ~Copyable>(
        count: Int,
        body: (Span<UInt8>) throws -> T
    ) async throws -> T {
        try await buffer.peek(count: count, body: body, from: &baseStream)
    }
}

extension BufferedInputStream where BaseStream: ~Copyable {
    // optimized version of read<T: FixedWidthInteger>()
    @inlinable // TODO: benchmark @inlinable
    public mutating func read(_ type: UInt8.Type) async throws -> UInt8 {
        try await buffer.read(type, from: &baseStream)
    }

    @inlinable
    public mutating func read<T: FixedWidthInteger>(_ type: T.Type) async throws -> T {
        try await buffer.read(type, from: &baseStream)
    }

    @inlinable
    public mutating func read<T: ~Copyable>(
        count: Int,
        body: (Span<UInt8>) throws -> T
    ) async throws -> T {
        try await buffer.read(count: count, from: &baseStream, body: body)
    }

    @inlinable
    public mutating func read<T: ~Copyable>(
        mode: PredicateMode,
        while predicate: (UInt8) -> Bool,
        body: (Span<UInt8>) throws -> T
    ) async throws -> T {
        try await buffer.read(
            mode: mode, while: predicate, from: &baseStream, body: body)
    }
}

extension BufferedInputStream where BaseStream: ~Copyable {
    public mutating func consume(count: Int) async throws {
        try await buffer.consume(count: count, from: &baseStream)
    }

    public mutating func consume(_ byte: UInt8) async throws -> Bool {
        try await buffer.consume(byte, from: &baseStream)
    }

    @inlinable
    public mutating func consume(
        mode: PredicateMode,
        while predicate: (UInt8) -> Bool
    ) async throws {
        try await buffer.consume(mode: mode, while: predicate, from: &baseStream)
    }
}
