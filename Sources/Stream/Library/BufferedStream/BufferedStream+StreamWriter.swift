extension BufferedStream: StreamWriter where BaseStream: ~Copyable {
    public mutating func write(_ byte: UInt8) async throws {
        try await output.write(byte: byte, to: &baseStream)
    }

    public mutating func write<T: FixedWidthInteger>(_ value: T) async throws {
        try await output.write(value: value, to: &baseStream)
    }

    public mutating func writeAll(_ bytes: Span<UInt8>) async throws {
        try await output.writeAll(bytes, to: &baseStream)
    }
}
