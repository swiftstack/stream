#if !hasFeature(Embedded)

import Stream

// Microbenchmarks for the buffered streams: copy 32 MiB through
// BufferedInputStream/BufferedOutputStream and compare with raw MemoryStream
// copies. Every iteration does the same amount of work, so the numbers are
// directly comparable between runs and between API versions.

let size = 32 << 20
let pattern = [UInt8](repeating: 0xAB, count: size)

// MARK: - buffered input

func bufferedInput(capacity: Int, chunkSize: Int) async throws {
    var memory = MemoryStream(capacity: size)
    _ = try memory.write(pattern.span)
    try memory.seek(to: 0, from: .begin)

    var input = BufferedInputStream(baseStream: memory, capacity: capacity)
    var chunk = [UInt8](repeating: 0, count: chunkSize)
    var span = chunk.mutableSpan
    var total = 0
    while total < size {
        let count = try await input.read(to: &span)
        guard count > 0 else { break }
        total += count
    }
    precondition(total == size, "read \(total) of \(size)")
}

// MARK: - buffered output

func bufferedOutput(capacity: Int, chunkSize: Int) async throws {
    let memory = MemoryStream()
    var output = BufferedOutputStream(baseStream: memory, capacity: capacity)
    let chunk = [UInt8](repeating: 0xCD, count: chunkSize)
    var written = 0
    while written < size {
        _ = try await output.write(chunk.span)
        written += chunkSize
    }
    try await output.flush()
    precondition(output.baseStream.byteCount == size, "wrote \(output.baseStream.byteCount) of \(size)")
}

// MARK: - memory stream baseline

func memoryInput(chunkSize: Int) throws {
    var memory = MemoryStream(capacity: size)
    _ = try memory.write(pattern.span)
    try memory.seek(to: 0, from: .begin)

    var chunk = [UInt8](repeating: 0, count: chunkSize)
    var span = chunk.mutableSpan
    var total = 0
    while total < size {
        let count = try memory.read(to: &span)
        guard count > 0 else { break }
        total += count
    }
    precondition(total == size)
}

func memoryOutput(chunkSize: Int) throws {
    var memory = MemoryStream()
    let chunk = [UInt8](repeating: 0xCD, count: chunkSize)
    var written = 0
    while written < size {
        _ = try memory.write(chunk.span)
        written += chunkSize
    }
    precondition(memory.byteCount == size)
}

// MARK: - [UInt8] vs Span<UInt8>

func memoryWriteSpan(chunkSize: Int) throws {
    var memory = MemoryStream()
    let chunk = [UInt8](repeating: 0xCD, count: chunkSize)
    var written = 0
    while written < size {
        try memory.writeAll(chunk.span)
        written += chunkSize
    }
    precondition(memory.byteCount == size)
}

func bufferedWriteSpan(capacity: Int, chunkSize: Int) async throws {
    let memory = MemoryStream()
    var output = BufferedOutputStream(baseStream: memory, capacity: capacity)
    let chunk = [UInt8](repeating: 0xCD, count: chunkSize)
    var written = 0
    while written < size {
        try await output.writeAll(chunk.span)
        written += chunkSize
    }
    try await output.flush()
    precondition(output.baseStream.byteCount == size)
}

// MARK: - typed integer reads

func memoryReadIntegers<T: FixedWidthInteger>(
    _ type: T.Type,
    count: Int
) throws {
    let bytes = [UInt8](repeating: 0, count: count * MemoryLayout<T>.size)
    var memory = MemoryStream(copying: bytes.span)
    var sum: T = 0
    for _ in 0..<count {
        sum &+= try memory.read(T.self)
    }
    precondition(sum == 0)
}

func bufferedReadIntegers<T: FixedWidthInteger>(
    _ type: T.Type,
    count: Int
) async throws {
    let bytes = [UInt8](repeating: 0, count: count * MemoryLayout<T>.size)
    let memory = MemoryStream(copying: bytes.span)
    var input = BufferedInputStream(baseStream: memory, capacity: 4096)
    var sum: T = 0
    for _ in 0..<count {
        sum &+= try await input.read(T.self)
    }
    precondition(sum == 0)
}

// MARK: - run

let configurations = [
    (capacity: 4096, chunkSize: 4096),
    (capacity: 256, chunkSize: 64),
]

print("stream benchmarks: \(size >> 20) MiB per iteration")

for configuration in configurations {
    let label = "capacity \(configuration.capacity), chunk \(configuration.chunkSize)"
    try await measure("buffered input  (\(label))") {
        try await bufferedInput(
            capacity: configuration.capacity,
            chunkSize: configuration.chunkSize)
    }
    try await measure("buffered output (\(label))") {
        try await bufferedOutput(
            capacity: configuration.capacity,
            chunkSize: configuration.chunkSize)
    }
}

try await measure("memory input  (chunk 4096)") {
    try memoryInput(chunkSize: 4096)
}
try await measure("memory output (chunk 4096)") {
    try memoryOutput(chunkSize: 4096)
}

#endif

try await measure("memory read UInt32 (1M)") {
    try memoryReadIntegers(UInt32.self, count: 1_000_000)
}
try await measure("buffered read UInt32 (1M)") {
    try await bufferedReadIntegers(UInt32.self, count: 1_000_000)
}
try await measure("memory read UInt64 (1M)") {
    try memoryReadIntegers(UInt64.self, count: 1_000_000)
}
try await measure("buffered read UInt64 (1M)") {
    try await bufferedReadIntegers(UInt64.self, count: 1_000_000)
}
try await measure("memory read Int8 (1M)") {
    try memoryReadIntegers(Int8.self, count: 1_000_000)
}
try await measure("buffered read Int8 (1M)") {
    try await bufferedReadIntegers(Int8.self, count: 1_000_000)
}

for chunkSize in [4096, 64] {
    try await measure("memory   write Span    (chunk \(chunkSize))") {
        try memoryWriteSpan(chunkSize: chunkSize)
    }
    try await measure("buffered write Span    (chunk \(chunkSize))") {
        try await bufferedWriteSpan(capacity: 256, chunkSize: chunkSize)
    }
}
