extension BufferedStream: StreamWriter {
    public func write(_ byte: UInt8) async throws {
        try await outputStream.write(byte)
    }

    public func write<T: FixedWidthInteger>(_ value: T) async throws {
        try await outputStream.write(value)
    }

    public func writeAll(_ bytes: Span<UInt8>) async throws {
        try await outputStream.writeAll(bytes)
    }

}
