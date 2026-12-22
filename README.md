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

## Contracts

`InputStream.read(to:)` returns the number of bytes written, at most
`buffer.count`. `0` means end of stream.

`OutputStream.write(_:)` returns the number of bytes accepted (a partial write
is normal), or `0` when no progress is possible. `writeAll` and `flush` treat
`0` as `StreamError.writeFailed`. If `write` throws, bytes reported by earlier
successful calls are the only ones the caller may assume written.

`StreamReader`:

- `read<T: FixedWidthInteger>` reads big-endian (network byte order), matching
  `StreamWriter.write<T>`;
- `read`/`peek`/`consume` throw `StreamError.insufficientData` when the
  requested count is not available;
- `PredicateMode.strict` throws at EOF, `.untilEnd` returns what is available;
- a `body` closure runs before the read position advances: if it throws, the
  position does not move;
- `cache(count:)` returns `false` when fewer than `count` bytes can be
  buffered.

`Seekable.position` is the logical position (buffered bytes accounted for).
A successful `seek` discards buffered data; after a failed `seek` the position
is unspecified.

`BufferedStream` flushes pending output before reading from the shared base
stream. `MemoryStream` and the buffered streams follow the same rules; a
difference is a bug.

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
try await stream.write(bytes.span)
try await stream.flush()
```

## See also

[NetworkStream](https://github.com/swiftstack/network)
[File+Stream](https://github.com/swiftstack/filesystem)
