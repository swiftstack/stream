extension StreamWriter where Self: ~Copyable {
    // FIXME: Generalize SubStream type
    public mutating func withSubStreamWriter<Size: FixedWidthInteger>(
        sizedBy type: Size.Type,
        includingHeader: Bool = false,
        task: (inout MemoryStream) async throws -> Void
    ) async throws {
        var output = MemoryStream()
        try await task(&output)
        let length = output.byteCount
        let sizeHeader: Size
        if includingHeader {
            let headerSize = MemoryLayout<Size>.size
            let (total, overflow) = length.addingReportingOverflow(headerSize)
            guard !overflow, let header = Size(exactly: total) else {
                throw StreamError.invalidLength
            }
            sizeHeader = header
        } else {
            guard let header = Size(exactly: length) else {
                throw StreamError.invalidLength
            }
            sizeHeader = header
        }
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
        try await type.init(output.byteCount).write(to: &self)
        try await writeAll(output.span)
    }
}
