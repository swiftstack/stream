public enum SeekOrigin {
    case begin, current, end
}

public protocol Seekable: ~Copyable {
    var position: Int { get throws }

    mutating func seek(to offset: Int, from origin: SeekOrigin) async throws
}

public extension Seekable where Self: ~Copyable {
    mutating func seek(to origin: SeekOrigin) async throws {
        try await seek(to: 0, from: origin)
    }
}
