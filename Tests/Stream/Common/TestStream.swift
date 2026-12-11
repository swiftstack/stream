import Stream

final class TestStream: Stream {
    var bytes = [UInt8]()

    func read(
        to buffer: inout MutableSpan<UInt8>
    ) -> Int {
        let count = min(bytes.count, buffer.count)
        for index in 0..<count {
            buffer[index] = bytes[index]
        }
        bytes.removeFirst(count)
        return count
    }

    func write(
        from buffer: Span<UInt8>
    ) -> Int {
        for index in 0..<buffer.count {
            bytes.append(buffer[index])
        }
        return buffer.count
    }
}
