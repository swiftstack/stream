extension StreamReader {
    @inlinable
    public func readUntilEnd() async throws -> UniqueArray<UInt8> {
        try await readUntilEnd(body: { UniqueArray(copying: $0) })
    }
}
