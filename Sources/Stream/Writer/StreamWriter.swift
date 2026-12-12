import UniqueString

public protocol StreamWriter: AnyObject {
    func write(_ byte: UInt8) async throws
    func write<T: FixedWidthInteger>(_ value: T) async throws
    func writeAll(_ bytes: Span<UInt8>) async throws
    func flush() async throws
}

extension StreamWriter {
    @inline(always)
    public func write(_ bytes: [UInt8]) async throws {
        try await writeAll(bytes.span)
    }

    @inline(always)
    public func write(_ string: String) async throws {
        try await write([UInt8](string.utf8))
    }

    public func write(_ string: borrowing UniqueString) async throws {
        var bytes = UniqueArray<UInt8>()
        string.withUTF8Span { bytes.append(copying: $0) }
        try await writeAll(bytes.span)
    }
}
