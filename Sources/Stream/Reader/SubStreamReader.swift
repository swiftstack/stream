extension StreamReader where Self: ~Copyable {
    // FIXME: Generalize SubStream type
    public mutating func withSubStreamReader<Size: FixedWidthInteger, Result: ~Copyable>(
        sizedBy type: Size.Type,
        includingHeader: Bool = false,
        body: (inout MemoryStream) async throws -> Result
    ) async throws -> Result {
        let size = try await read(type)
        let headerSize = MemoryLayout<Size>.size
        let length: Int
        if includingHeader {
            guard let total = Int(exactly: size), total >= headerSize else {
                throw StreamError.invalidLength
            }
            length = total - headerSize
        } else {
            guard let value = Int(exactly: size), value >= 0 else {
                throw StreamError.invalidLength
            }
            length = value
        }
        return try await withSubStreamReader(limitedBy: length, body: body)
    }

    // FIXME: Generalize SubStream type
    public mutating func withSubStreamReader<Result: ~Copyable>(
        limitedBy limit: Int,
        body: (inout MemoryStream) async throws -> Result
    ) async throws -> Result {
        guard limit >= 0 else {
            throw StreamError.invalidLength
        }
        let bytes = try await read(count: limit)
        var stream = MemoryStream(taking: bytes)
        return try await body(&stream)
    }
}

extension StreamReader where Self: ~Copyable {
    // FIXME: Generalize SubStream type
    public mutating func withSubStreamReader<Size: LengthHeader, Result: ~Copyable>(
        sizedBy type: Size.Type,
        body: (inout MemoryStream) async throws -> Result
    ) async throws -> Result {
        let type = try await type.init(from: &self)
        return try await withSubStreamReader(limitedBy: type.value, body: body)
    }
}
