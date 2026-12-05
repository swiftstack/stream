extension BufferedOutputStream: StreamWriter {
    public func write(_ byte: UInt8) async throws {
        if available <= 0 {
            try await flush()
        }
        storage.advanced(by: buffered)
            .assumingMemoryBound(to: UInt8.self)
            .pointee = byte
        buffered += 1
    }

    public func write<T: FixedWidthInteger>(_ value: T) async throws {
        var value = value.bigEndian
        return try await write(&value, byteCount: MemoryLayout<T>.size)
    }

    public func write(_ buffer: UnsafeRawPointer, byteCount: Int) async throws {
        var written = 0
        while written < byteCount {
            let count = try await write(
                from: buffer.advanced(by: written),
                byteCount: byteCount - written
            )
            guard count > 0 else {
                throw StreamError.insufficientData
            }
            written += count
        }
    }
}
