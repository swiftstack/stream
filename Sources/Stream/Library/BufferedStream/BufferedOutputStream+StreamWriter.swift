extension BufferedOutputStream: StreamWriter {
    public func write(_ byte: UInt8) async throws {
        if available <= 0 {
            try await flush()
        }
        storage[buffered] = byte
        buffered += 1
    }

    public func write<T: FixedWidthInteger>(_ value: T) async throws {
        let byteCount = MemoryLayout<T>.size
        for offset in 0..<byteCount {
            let shift = (byteCount - 1 - offset) * 8
            try await write(UInt8(truncatingIfNeeded: value >> shift))
        }
    }

    public func write(_ buffer: Span<UInt8>) async throws {
        var written = 0
        while written < buffer.count {
            let count = try await write(
                from: buffer.extracting(droppingFirst: written)
            )
            guard count > 0 else {
                throw StreamError.insufficientData
            }
            written += count
        }
    }
}
