extension StreamReader where Self: ~Copyable {
    // FIXME: Generalize SubStream type
    public mutating func withSubStreamReader<Size: FixedWidthInteger, Result: ~Copyable>(
        sizedBy type: Size.Type,
        includingHeader: Bool = false,
        body: (inout MemoryStream) async throws -> Result
    ) async throws -> Result {
        let size = try await read(type)
        let length = includingHeader
            ? Int(size) - MemoryLayout<Size>.size
            : Int(size)
        return try await withSubStreamReader(limitedBy: length, body: body)
    }

    // FIXME: Generalize SubStream type
    public mutating func withSubStreamReader<Result: ~Copyable>(
        limitedBy limit: Int,
        body: (inout MemoryStream) async throws -> Result
    ) async throws -> Result {
        let bytes = try await read(count: limit)
        var stream = MemoryStream(bytes)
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
