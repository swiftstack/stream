import ASCII

extension StreamReader where Self: ~Copyable {
    public mutating func parse(_ type: Int.Type) async throws -> Int? {
        let isNegative: Bool
        do {
            isNegative = try await consume(.hyphenMinus)
        } catch StreamError.insufficientData {
            return nil
        }

        let result = try await read(while: isDigit) {
            return Int($0)
        }
        guard let integer = result else {
            return nil
        }

        return isNegative ? -integer : integer
    }

    public mutating func parse(_ type: Double.Type) async throws -> Double? {
        var bytes = UniqueArray<UInt8>()

        try await read(while: isDigit) {
            bytes.append(copying: $0)
        }

        if let result = try? await consume(.period), result == true {
            bytes.append(.period)
            try await read(while: isDigit) {
                bytes.append(copying: $0)
            }
        }

        let string = bytes.span.withUnsafeBufferPointer {
            String(decoding: $0, as: UTF8.self)
        }
        return Double(string)
    }

}

private func isDigit(_ byte: UInt8) -> Bool {
    byte >= .zero && byte <= .nine
}

extension Int {
    fileprivate init?(_ bytes: Span<UInt8>) {
        guard bytes.count > 0 else {
            return nil
        }
        var value = 0
        for index in 0..<bytes.count {
            // FIXME: overflow is not handled yet
            value *= 10
            value += Int(bytes[index] - .zero)
        }
        self = value
    }
}
