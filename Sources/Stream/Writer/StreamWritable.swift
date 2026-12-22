public protocol StreamWritable {
    func write<T: ~Copyable & StreamWriter>(to stream: inout T) async throws
}

public extension StreamWriter where Self: ~Copyable {
    mutating func write<T: StreamWritable>(_ value: T) async throws {
        try await value.write(to: &self)
    }
}
