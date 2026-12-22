import ASCII
import Number

extension StreamReader where Self: ~Copyable {
    public mutating func parse(_ type: Int.Type) async throws -> Int? {
        var token = UniqueArray<UInt8>()
        guard let first = try await byte(at: 0) else {
            return nil
        }
        if first == .hyphenMinus {
            guard let second = try await byte(at: 1), isDigit(second) else {
                return nil
            }
            _ = try await consume(.hyphenMinus)
            token.append(.hyphenMinus)
        } else if !isDigit(first) {
            return nil
        }

        let count = try await read(while: isDigit) { bytes in
            token.append(copying: bytes)
            return bytes.count
        }
        guard count > 0 else {
            return nil
        }
        return Number.parse(token.span, as: Int.self)
    }

    public mutating func parse(_ type: Double.Type) async throws -> Double? {
        var token = UniqueArray<UInt8>()
        guard let first = try await byte(at: 0) else {
            return nil
        }

        let startsWithPeriod: Bool
        if first == .hyphenMinus {
            guard let second = try await byte(at: 1) else {
                return nil
            }
            if isDigit(second) {
                startsWithPeriod = false
            } else if second == .period {
                guard let third = try await byte(at: 2),
                      isDigit(third) else {
                    return nil
                }
                startsWithPeriod = true
            } else {
                return nil
            }
            _ = try await consume(.hyphenMinus)
            token.append(.hyphenMinus)
        } else if first == .period {
            guard let second = try await byte(at: 1), isDigit(second) else {
                return nil
            }
            startsWithPeriod = true
        } else if isDigit(first) {
            startsWithPeriod = false
        } else {
            return nil
        }

        var allowsExponent = true
        if startsWithPeriod {
            _ = try await consume(.period)
            token.append(.period)
            let count = try await read(while: isDigit) { bytes in
                token.append(copying: bytes)
                return bytes.count
            }
            guard count > 0 else {
                return nil
            }
        } else {
            let count = try await read(while: isDigit) { bytes in
                token.append(copying: bytes)
                return bytes.count
            }
            guard count > 0 else {
                return nil
            }
            if try await consumeIfPresent(.period) {
                token.append(.period)
                let fractionCount = try await read(while: isDigit) { bytes in
                    token.append(copying: bytes)
                    return bytes.count
                }
                // `42.` is accepted as 42, but `42.e3` is not a number:
                // leave the exponent unread, as before.
                if fractionCount == 0 {
                    allowsExponent = false
                }
            }
        }

        if allowsExponent,
           let marker = try await byte(at: 0),
           marker == .e || marker == .E {
            let next = try await byte(at: 1)
            var sign: UInt8?
            var hasExponentDigits = false
            if let next {
                if isDigit(next) {
                    hasExponentDigits = true
                } else if next == .plus || next == .hyphenMinus {
                    if let third = try await byte(at: 2), isDigit(third) {
                        sign = next
                        hasExponentDigits = true
                    }
                }
            }
            if hasExponentDigits {
                _ = try await consume(marker)
                token.append(marker)
                if let sign {
                    _ = try await consume(sign)
                    token.append(sign)
                }
                try await read(while: isDigit) { bytes in
                    token.append(copying: bytes)
                }
            }
        }

        return Number.parse(token.span, as: Double.self)
    }
}

private extension StreamReader where Self: ~Copyable {
    /// Returns the byte at `offset` from the current position, or `nil` at EOF.
    mutating func byte(at offset: Int) async throws -> UInt8? {
        do {
            return try await peek(count: offset + 1) { bytes in
                bytes[offset]
            }
        } catch StreamError.insufficientData {
            return nil
        }
    }

    /// Consumes `byte` if it is next, returning `false` at EOF or on mismatch.
    mutating func consumeIfPresent(_ byte: UInt8) async throws -> Bool {
        do {
            return try await consume(byte)
        } catch StreamError.insufficientData {
            return false
        }
    }
}

private func isDigit(_ byte: UInt8) -> Bool {
    byte >= .zero && byte <= .nine
}
