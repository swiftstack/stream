public enum StreamError: Error {
    case notEnoughSpace
    case insufficientData
    case invalidSeekOffset
    case ambiguousPosition
}
