import UniqueString

extension UniqueArray where Element: Copyable {
    /// Creates an array by copying the elements of a span.
    @usableFromInline
    internal init(copying source: Span<Element>) {
        self.init(minimumCapacity: source.count)
        self.append(copying: source)
    }
}
