# Stream

Byte streams over files, sockets and anything else that can read and write
contiguous memory, with buffering and a lot of reader/writer sugar.

- `InputStream` / `OutputStream` operate on `Span<UInt8>` and
  `MutableSpan<UInt8>` — no `Unsafe*` pointers in the public API.
- `StreamReader` / `StreamWriter` add typed reads and writes. Owned buffers
  are `UniqueArray<UInt8>`, text is `UniqueString`.
- `MemoryStream` is an in-memory stream over `UniqueArray<UInt8>`.
- `BufferedStream` wraps any stream with buffered input and output.

## Package.swift

```swift
.package(url: "https://github.com/swiftstack/stream.git", branch: "dev")
```

## Usage

```swift
import Stream

let network = NetworkStream(socket: socket)
let stream = BufferedStream(baseStream: network)

// Read into a UniqueArray<UInt8>
let bytes = try await stream.read(count: 10)

// Read into caller-provided storage
var buffer = [UInt8](repeating: 0, count: 10)
var span = buffer.mutableSpan
let count = try await stream.read(to: &span)

// Write and flush
try await stream.write(from: bytes.span)
try await stream.flush()
```

## See also

[NetworkStream](https://github.com/swiftstack/network)
[File+Stream](https://github.com/swiftstack/filesystem)
