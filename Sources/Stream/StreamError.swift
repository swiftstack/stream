public enum StreamError: Error, Equatable, Sendable {
    case notEnoughSpace
    case insufficientData
    case writeFailed
    case invalidSeekOffset
    case ambiguousPosition
}
