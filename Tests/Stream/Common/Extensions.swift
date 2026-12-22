import Testing
@testable import Stream
import UniqueString

extension MemoryStream {
    /// The whole backing storage.
    var bytes: [UInt8] {
        (0..<storage.count).map { storage[$0] }
    }

    /// The written extent.
    var writtenBytes: [UInt8] {
        (0..<byteCount).map { storage[$0] }
    }
}

extension Array where Element == UInt8 {
    mutating func withMutableSpan<R>(
        _ body: (inout MutableSpan<UInt8>) throws -> R
    ) rethrows -> R {
        try withUnsafeMutableBufferPointer { buffer in
            var span = MutableSpan(_unsafeElements: buffer)
            return try body(&span)
        }
    }

    mutating func withMutableSpan<R>(
        _ count: Int,
        _ body: (inout MutableSpan<UInt8>) throws -> R
    ) rethrows -> R {
        try withUnsafeMutableBufferPointer { buffer in
            var span = MutableSpan(
                _unsafeElements: UnsafeMutableBufferPointer(
                    rebasing: buffer[..<count]))
            return try body(&span)
        }
    }
}

extension TestStream {
    func write(
        _ array: [Int],
        byteCount: Int
    ) throws -> Int {
        let array = array.map(UInt8.init)
        return write(array.span.extracting(first: byteCount))
    }
}

extension MemoryStream {
    mutating func write(
        _ array: [Int],
        byteCount: Int
    ) throws -> Int {
        let array = array.map(UInt8.init)
        return try write(array.span.extracting(first: byteCount))
    }
}

extension BufferedStream where BaseStream: ~Copyable {
    mutating func write(
        _ array: [Int],
        byteCount: Int
    ) async throws -> Int {
        let array = array.map(UInt8.init)
        return try await write(array.span.extracting(first: byteCount))
    }
}

extension BufferedOutputStream where BaseStream: ~Copyable {
    mutating func write(
        _ array: [Int],
        byteCount: Int
    ) async throws -> Int {
        let array = array.map(UInt8.init)
        return try await write(array.span.extracting(first: byteCount))
    }
}

extension UniqueArray where Element: Copyable {
    /// The elements as an array, for comparisons in tests.
    var array: [Element] {
        var result: [Element] = []
        result.reserveCapacity(count)
        for index in 0..<count {
            result.append(self[index])
        }
        return result
    }
}

extension UniqueString {
    /// The contents as a standard library string, for comparisons in tests.
    var string: String {
        withUTF8 { String(decoding: $0, as: UTF8.self) }
    }
}

extension Optional where Wrapped == UniqueString {
    /// The contents as a standard library string, for comparisons in tests.
    var string: String? {
        switch self {
        case .some(let value): return value.string
        case .none: return nil
        }
    }
}

/// Compares a read line with the expected standard library string.
func expectLine(
    _ line: borrowing UniqueString?,
    _ expected: String?,
    sourceLocation: SourceLocation = #_sourceLocation
) {
    let actual = line.string
    #expect(actual == expected, sourceLocation: sourceLocation)
}

func typeName<T: ~Copyable>(of value: borrowing T) -> String {
    String(describing: T.self)
}

func requireInputStream<T: ~Copyable & InputStream>(_ stream: borrowing T) {}
func requireOutputStream<T: ~Copyable & OutputStream>(_ stream: borrowing T) {}
func requireSeekable<T: ~Copyable & Seekable>(_ stream: borrowing T) {}
