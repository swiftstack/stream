public struct AllowedBytes: Sendable {
    /// A 256-bit lookup table, four 64-bit words.
    @usableFromInline
    var bits: InlineArray<4, UInt64>

    public init(byteSet set: Set<UInt8>) {
        var bits = InlineArray<4, UInt64>(repeating: 0)
        for byte in set {
            let index = Int(byte)
            bits[index >> 6] |= 1 &<< UInt64(index & 63)
        }
        self.bits = bits
    }

    public init(asciiTable table: AllowedASCII) {
        var bits = InlineArray<4, UInt64>(repeating: 0)
        for index in 0..<256 where table[index] {
            bits[index >> 6] |= 1 &<< UInt64(index & 63)
        }
        self.bits = bits
    }

    @inlinable
    func contains(_ byte: UInt8) -> Bool {
        let index = Int(byte)
        return bits[index >> 6] & (1 &<< UInt64(index & 63)) != 0
    }
}

extension StreamReader where Self: ~Copyable {
    @inlinable
    @inline(always)
    public mutating func read<T: ~Copyable>(
        allowedBytes: AllowedBytes,
        body: (Span<UInt8>) throws -> T
    ) async throws -> T {
        let table = allowedBytes
        return try await read(
            mode: .untilEnd,
            while: { table.contains($0) },
            body: body)
    }

    @inlinable
    @inline(always)
    public mutating func read(allowedBytes: AllowedBytes) async throws -> UniqueArray<UInt8> {
        let table = allowedBytes
        return try await read(while: { table.contains($0) })
    }
}

/// A 256-entry ASCII lookup table.
public typealias AllowedASCII = InlineArray<256, Bool>
