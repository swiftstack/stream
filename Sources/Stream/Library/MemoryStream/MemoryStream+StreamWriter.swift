import UniqueString

extension MemoryStream: StreamWriter {
    public mutating func write(_ byte: UInt8) throws {
        if available <= 0 && expandable {
            try reallocate(reserving: 1)
        }
        guard available > 0 else {
            throw StreamError.notEnoughSpace
        }
        zeroFillGap()
        storage[position] = byte
        position += 1
        byteCount = max(byteCount, position)
    }

    public mutating func write<T: FixedWidthInteger>(_ value: T) throws {
        let size = MemoryLayout<T>.size
        if size > available && expandable {
            try reallocate(reserving: size)
        }
        guard size <= available else {
            throw StreamError.notEnoughSpace
        }
        zeroFillGap()
        for offset in 0..<size {
            let shift = (size - 1 - offset) * 8
            storage[position + offset] = UInt8(truncatingIfNeeded: value >> shift)
        }
        position += size
        byteCount = max(byteCount, position)
    }

    public mutating func writeAll(_ bytes: Span<UInt8>) throws {
        guard try write(bytes) == bytes.count else {
            throw StreamError.notEnoughSpace
        }
    }

    public mutating func flush() throws {
    }
}

extension MemoryStream {
    public mutating func write(_ bytes: [UInt8]) throws {
        try writeAll(bytes.span)
    }

    public mutating func write(_ string: String) throws {
        try write([UInt8](string.utf8))
    }

    public mutating func write(_ string: borrowing UniqueString) throws {
        try string.withUTF8Span { source in
            try writeAll(source)
        }
    }
}
