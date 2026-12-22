extension StreamReader where Self: ~Copyable {
    @inlinable
    public mutating func readUntilEnd() async throws -> UniqueArray<UInt8> {
        try await readUntilEnd(body: { UniqueArray(copying: $0) })
    }
}
