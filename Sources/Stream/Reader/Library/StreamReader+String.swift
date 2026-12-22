import UniqueString

extension StreamReader where Self: ~Copyable {
    @inlinable
    public mutating func peek(count: Int, as type: String.Type) async throws -> String {
        try await peek(count: count) { bytes in
            bytes.withUnsafeBufferPointer { String(decoding: $0, as: UTF8.self) }
        }
    }

    @inlinable
    public mutating func read(count: Int, as type: String.Type) async throws -> String {
        try await read(count: count) { bytes in
            bytes.withUnsafeBufferPointer { String(decoding: $0, as: UTF8.self) }
        }
    }

    @inlinable
    public mutating func read(
        mode: PredicateMode,
        while predicate: (UInt8) -> Bool,
        as type: String.Type
    ) async throws -> String {
        try await read(mode: mode, while: predicate) { bytes in
            bytes.withUnsafeBufferPointer { String(decoding: $0, as: UTF8.self) }
        }
    }

    @inlinable
    public mutating func readUntilEnd(as type: String.Type) async throws -> String {
        try await read(mode: .untilEnd, while: { _ in true }, as: type)
    }

    @inlinable
    public mutating func peek(count: Int, as type: UniqueString.Type) async throws -> UniqueString {
        try await peek(count: count) { UniqueString(decoding: $0) }
    }

    @inlinable
    public mutating func read(count: Int, as type: UniqueString.Type) async throws -> UniqueString {
        try await read(count: count) { UniqueString(decoding: $0) }
    }

    @inlinable
    public mutating func read(
        mode: PredicateMode,
        while predicate: (UInt8) -> Bool,
        as type: UniqueString.Type
    ) async throws -> UniqueString {
        try await read(mode: mode, while: predicate) { UniqueString(decoding: $0) }
    }

    @inlinable
    public mutating func readUntilEnd(as type: UniqueString.Type) async throws -> UniqueString {
        try await read(mode: .untilEnd, while: { _ in true }, as: type)
    }
}
