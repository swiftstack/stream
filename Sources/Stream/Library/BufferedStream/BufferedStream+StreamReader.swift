extension BufferedStream: StreamReader where BaseStream: ~Copyable {
    public mutating func cache(count: Int) async throws -> Bool {
        try await input.cache(count: count, from: &baseStream)
    }

    public mutating func peek() async throws -> UInt8 {
        try await input.peek(from: &baseStream)
    }

    public mutating func peek<T: ~Copyable>(
        count: Int,
        body: (Span<UInt8>) throws -> T
    ) async throws -> T {
        try await input.peek(count: count, body: body, from: &baseStream)
    }

    public mutating func read<T: FixedWidthInteger>(_ type: T.Type) async throws -> T {
        try await input.read(type, from: &baseStream)
    }

    public mutating func read<T: ~Copyable>(
        count: Int,
        body: (Span<UInt8>) throws -> T
    ) async throws -> T {
        try await input.read(count: count, from: &baseStream, body: body)
    }

    public mutating func read<T: ~Copyable>(
        mode: PredicateMode,
        while predicate: (UInt8) -> Bool,
        body: (Span<UInt8>) throws -> T
    ) async throws -> T {
        try await input.read(
            mode: mode, while: predicate, from: &baseStream, body: body)
    }

    public mutating func consume(count: Int) async throws {
        try await input.consume(count: count, from: &baseStream)
    }

    public mutating func consume(_ byte: UInt8) async throws -> Bool {
        try await input.consume(byte, from: &baseStream)
    }

    public mutating func consume(
        mode: PredicateMode,
        while predicate: (UInt8) -> Bool
    ) async throws {
        try await input.consume(mode: mode, while: predicate, from: &baseStream)
    }
}
