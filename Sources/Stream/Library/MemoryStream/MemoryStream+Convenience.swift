import UniqueString

public extension MemoryStream {
    init(copying bytes: Span<UInt8>) {
        self.expandable = false
        self.storage = UniqueArray(minimumCapacity: bytes.count)
        self.storage.append(copying: bytes)
        self.byteCount = bytes.count
    }

    init(taking bytes: consuming UniqueArray<UInt8>) {
        let count = bytes.count
        self.expandable = false
        self.storage = bytes
        self.byteCount = count
    }

    init(_ bytes: borrowing UniqueArray<UInt8>) {
        self.init(copying: bytes.span)
    }

    init(_ string: String) {
        self.expandable = false
        self.storage = UniqueArray()
        var string = string
        string.withUTF8 { source in
            storage.append(copying: source)
        }
        self.byteCount = storage.count
    }

    init(_ string: borrowing UniqueString) {
        self.expandable = false
        self.storage = UniqueArray()
        string.withUTF8Span { source in
            guard !source.isEmpty else { return }
            storage.append(copying: source)
        }
        self.byteCount = storage.count
    }
}
