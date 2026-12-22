extension StreamWriter where Self: ~Copyable {
    // FIXME: Generalize SubStream type
    public mutating func withSubStreamWriter<Size: FixedWidthInteger>(
        sizedBy type: Size.Type,
        includingHeader: Bool = false,
        task: (inout MemoryStream) async throws -> Void
    ) async throws {
        var output = MemoryStream()
        try await task(&output)
        let sizeHeader = includingHeader
            ? Size(output.position + MemoryLayout<Size>.size)
            : Size(output.position)
        try await write(sizeHeader)
        try await writeAll(output.span)
    }

    // FIXME: Generalize SubStream type
    public mutating func withSubStreamWriter<Size: LengthHeader>(
        sizedBy type: Size.Type,
        task: (inout MemoryStream) async throws -> Void
    ) async throws {
        var output = MemoryStream()
        try await task(&output)
        try await type.init(output.position).write(to: &self)
        try await writeAll(output.span)
    }
}
