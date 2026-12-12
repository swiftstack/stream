extension StreamWriter {
    // FIXME: Generalize SubStream type
    public func withSubStreamWriter<Size: FixedWidthInteger>(
        sizedBy type: Size.Type,
        includingHeader: Bool = false,
        task: (MemoryStream) async throws -> Void
    ) async throws {
        let output = MemoryStream()
        try await task(output)
        let sizeHeader = includingHeader
            ? Size(output.position + MemoryLayout<Size>.size)
            : Size(output.position)
        try await write(sizeHeader)
        try await writeAll(output.span)
    }

    // FIXME: Generalize SubStream type
    public func withSubStreamWriter<Size: LengthHeader>(
        sizedBy type: Size.Type,
        task: (MemoryStream) async throws -> Void
    ) async throws {
        let output = MemoryStream()
        try await task(output)
        try await type.init(output.position).write(to: self)
        try await writeAll(output.span)
    }
}
