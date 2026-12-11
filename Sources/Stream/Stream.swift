public typealias Stream = InputStream & OutputStream

// The core protocols are noncopyable and work with spans instead of raw
// pointers: no unsafe types appear in the public API.

public protocol InputStream: ~Copyable {
    func read(
        to buffer: inout MutableSpan<UInt8>
    ) async throws -> Int
}

public protocol OutputStream: ~Copyable {
    func write(
        from buffer: Span<UInt8>
    ) async throws -> Int
}
