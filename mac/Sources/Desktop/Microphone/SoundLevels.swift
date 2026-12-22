import Synchronization

public final class SoundLevels: Sendable {
    public static let barCount = 72
    private static let shownSamples = 1_152
    private let recent = Mutex<[Float]>([])

    public init() {}

    public var current: [Float] {
        let samples = recent.withLock { $0 }
        let width = samples.count / Self.barCount
        guard width > 0 else { return [Float](repeating: 0, count: Self.barCount) }
        return (0..<Self.barCount).map { bar in
            samples[(bar * width)..<((bar + 1) * width)].reduce(Float(0)) { max($0, abs($1)) }
        }
    }

    func clear() {
        recent.withLock { $0 = [] }
    }

    func hear(_ samples: [Float]) {
        recent.withLock { $0 = ($0 + samples).suffix(Self.shownSamples) }
    }
}
