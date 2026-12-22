public enum StreamError: Error, Equatable, Sendable {
    case notEnoughSpace
    case insufficientData
    case writeFailed
    case invalidArgument
    case invalidLength
    case invalidSeekOffset
    case ambiguousPosition
}
