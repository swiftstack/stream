import Testing
@testable import Stream

// Deterministic fuzzing: the same pseudo-random sequence drives the model and
// the stream, so any divergence is a real bug.

private struct LCG {
    var state: UInt64

    mutating func next(_ bound: Int) -> Int {
        state = state &* 6364136223846793005 &+ 1442695040888963407
        return Int(state >> 33) % bound
    }

    mutating func byte() -> UInt8 {
        UInt8(truncatingIfNeeded: next(256))
    }
}

@Test("MemoryStream read/write/seek matches a model")
func memoryStreamFuzz() throws {
    var random = LCG(state: 0x1234_5678_9ABC_DEF0)
    let stream = MemoryStream(reservingCapacity: 16)
    var model: [UInt8] = []
    var position = 0

    for _ in 0..<500 {
        switch random.next(3) {
        case 0: // write
            let count = random.next(20)
            let bytes = (0..<count).map { _ in random.byte() }
            let written = try stream.write(from: bytes.span)
            #expect(written == count)
            if position + count > model.count {
                model.append(contentsOf: repeatElement(0, count: position + count - model.count))
            }
            for offset in 0..<count {
                model[position + offset] = bytes[offset]
            }
            position += count
        case 1: // read
            let count = random.next(20)
            var buffer = [UInt8](repeating: 0, count: count)
            let remain = max(0, model.count - position)
            let expected = min(count, remain)
            let read = try buffer.withMutableSpan { try stream.read(to: &$0) }
            #expect(read == expected)
            if read > 0 {
                #expect(buffer[..<read].elementsEqual(model[position..<(position + read)]))
            }
            position += read
        default: // seek
            let offset = random.next(40) - 10
            let target = position + offset
            guard target >= 0 && target <= stream.capacity else { continue }
            try stream.seek(to: offset, from: .current)
            position = target
            #expect(stream.position == position)
        }
    }

    #expect(stream.byteCount == model.count)
    #expect(Array(stream.bytes.prefix(model.count)) == model)
}

@Test("BufferedStream write/read roundtrip fuzz")
func bufferedStreamFuzz() async throws {
    var random = LCG(state: 0x0FED_CBA9_8765_4321)

    for _ in 0..<10 {
        let capacity = 1 + random.next(64)
        let memory = MemoryStream()
        let stream = BufferedStream(baseStream: memory, capacity: capacity)

        var written: [UInt8] = []
        for _ in 0..<50 {
            let count = random.next(80)
            let chunk = (0..<count).map { _ in random.byte() }
            _ = try await stream.write(from: chunk.span)
            written.append(contentsOf: chunk)
        }
        try await stream.flush()

        try await stream.seek(to: .begin)
        var readBack: [UInt8] = []
        while readBack.count < written.count {
            let count = min(1 + random.next(80), written.count - readBack.count)
            let part = try await stream.read(count: count)
            readBack.append(contentsOf: part.array)
        }
        #expect(readBack == written)
    }
}
