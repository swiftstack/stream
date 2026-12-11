#if !hasFeature(Embedded)

import Stream

let clock = ContinuousClock()

func milliseconds(_ duration: Duration) -> Double {
    let components = duration.components
    return Double(components.seconds) * 1000
        + Double(components.attoseconds) / 1e15
}

func format(_ milliseconds: Double) -> String {
    let whole = Int(milliseconds)
    let fraction = Int((milliseconds - Double(whole)) * 1000)
    let padded = fraction < 10 ? "00\(fraction)" : fraction < 100 ? "0\(fraction)" : "\(fraction)"
    return "\(whole).\(padded) ms"
}

func measure(
    _ name: String,
    iterations: Int = 3,
    _ body: () async throws -> Void
) async rethrows {
    var times: [Double] = []
    for _ in 0..<iterations {
        let start = clock.now
        try await body()
        times.append(milliseconds(clock.now - start))
    }
    times.sort()
    print("\(name): min \(format(times.first!))  median \(format(times[times.count / 2]))")
}

#endif
