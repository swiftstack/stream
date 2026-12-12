import UniqueString

public extension MemoryStream {
    convenience init(copying bytes: Span<UInt8>) {
        self.init(capacity: bytes.count)
        guard !bytes.isEmpty else { return }
        storage.replaceSubrange(0..<bytes.count, copying: bytes)
        byteCount = bytes.count
    }

    convenience init(_ bytes: borrowing UniqueArray<UInt8>) {
        self.init(capacity: bytes.count)
        guard bytes.count > 0 else { return }
        storage.replaceSubrange(0..<bytes.count, copying: bytes.span)
        byteCount = bytes.count
    }

    convenience init(_ string: String) {
        self.init(UniqueString(decoding: Array(string.utf8)))
    }

    convenience init(_ string: borrowing UniqueString) {
        self.init(capacity: string.utf8Count)
        string.withUTF8Span { source in
            guard !source.isEmpty else { return }
            storage.replaceSubrange(0..<source.count, copying: source)
            byteCount = source.count
        }
    }
}
