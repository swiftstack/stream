import UniqueString

/// Typed writing over a byte stream.
///
/// `write<T: FixedWidthInteger>` is big-endian, matching `StreamReader`.
/// `writeAll` retries partial writes and throws `StreamError.writeFailed`
/// when the base stream makes no progress.
public protocol StreamWriter: ~Copyable {
    mutating func write(_ byte: UInt8) async throws
    mutating func write<T: FixedWidthInteger>(_ value: T) async throws
    mutating func writeAll(_ bytes: Span<UInt8>) async throws
    mutating func flush() async throws
}

extension StreamWriter where Self: ~Copyable {
    @inlinable
    @inline(always)
    public mutating func write(_ bytes: [UInt8]) async throws {
        try await writeAll(bytes.span)
    }

    @inlinable
    @inline(always)
    public mutating func write(_ string: String) async throws {
        try await write([UInt8](string.utf8))
    }

    public mutating func write(_ string: borrowing UniqueString) async throws {
        var bytes = UniqueArray<UInt8>()
        string.withUTF8Span { bytes.append(copying: $0) }
        try await writeAll(bytes.span)
    }
}
