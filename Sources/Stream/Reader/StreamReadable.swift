public protocol StreamReadable {
    init<T: ~Copyable & StreamReader>(from stream: inout T) async throws
}

public extension StreamReader where Self: ~Copyable {
    mutating func read<T: StreamReadable>(_ type: T.Type) async throws -> T {
        try await T(from: &self)
    }
}
