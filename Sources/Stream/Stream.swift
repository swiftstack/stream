public typealias Stream = InputStream & OutputStream

// The core protocols are noncopyable and work with spans instead of raw
// pointers: no unsafe types appear in the public API.

public protocol InputStream: ~Copyable {
    /// Reads up to `buffer.count` bytes into `buffer`.
    ///
    /// - Returns: the number of bytes written, never more than
    ///   `buffer.count`. `0` means end of stream (or that no bytes were
    ///   available yet); it is the only EOF signal.
    mutating func read(
        to buffer: inout MutableSpan<UInt8>
    ) async throws -> Int
}

public protocol OutputStream: ~Copyable {
    /// Writes up to `buffer.count` bytes from `buffer`.
    ///
    /// - Returns: the number of bytes accepted, or `0` when no progress was
    ///   possible. A partial write is normal: the caller advances by the
    ///   returned count and retries the rest. `writeAll` and `flush` treat
    ///   `0` as `StreamError.writeFailed`.
    ///
    /// If this throws, only bytes reported by earlier successful calls may be
    /// assumed written: an implementation must not write data and then throw
    /// without reporting it.
    mutating func write(
        _ buffer: Span<UInt8>
    ) async throws -> Int
}
