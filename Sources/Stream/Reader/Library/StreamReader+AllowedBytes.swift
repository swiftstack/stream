public struct AllowedBytes: Sendable {
    @usableFromInline
    let buffer: AllowedASCII

    public init(byteSet set: Set<UInt8>) {
        var buffer = AllowedASCII(repeating: false)
        for byte in set {
            buffer[Int(byte)] = true
        }
        self.buffer = buffer
    }

    public init(asciiTable table: AllowedASCII) {
        self.buffer = table
    }
}

extension StreamReader where Self: ~Copyable {
    @inline(always)
    public mutating func read<T: ~Copyable>(
        allowedBytes: AllowedBytes,
        body: (Span<UInt8>) throws -> T
    ) async throws -> T {
        let buffer = allowedBytes.buffer
        return try await read(
            mode: .untilEnd,
            while: { buffer[Int($0)] },
            body: body)
    }

    @inline(always)
    public mutating func read(allowedBytes: AllowedBytes) async throws -> UniqueArray<UInt8> {
        let buffer = allowedBytes.buffer
        return try await read(while: { buffer[Int($0)] })
    }
}

/// A 256-entry ASCII lookup table.
public typealias AllowedASCII = InlineArray<256, Bool>
