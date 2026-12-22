public enum SeekOrigin {
    case begin, current, end
}

public protocol Seekable: ~Copyable {
    /// The logical position: the base position with buffered bytes accounted
    /// for.
    var position: Int { get throws }

    /// Moves the logical position.
    ///
    /// On success buffered data is discarded. On failure the position is
    /// unspecified, but implementations should leave both the buffers and the
    /// base stream untouched.
    mutating func seek(to offset: Int, from origin: SeekOrigin) async throws
}

public extension Seekable where Self: ~Copyable {
    mutating func seek(to origin: SeekOrigin) async throws {
        try await seek(to: 0, from: origin)
    }
}
