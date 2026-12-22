extension BufferedOutputStream: StreamWriter where BaseStream: ~Copyable {
    public mutating func write(_ byte: UInt8) async throws {
        try await buffer.write(byte: byte, to: &baseStream)
    }

    public mutating func write<T: FixedWidthInteger>(_ value: T) async throws {
        try await buffer.write(value: value, to: &baseStream)
    }

    public mutating func writeAll(_ buffer: Span<UInt8>) async throws {
        try await self.buffer.writeAll(buffer, to: &baseStream)
    }

    public mutating func flush() async throws {
        try await buffer.flush(to: &baseStream)
    }
}
