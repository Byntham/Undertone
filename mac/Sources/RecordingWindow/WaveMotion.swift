import Foundation
import Desktop

final class WaveMotion {
    enum Source {
        case microphone, thinking
    }

    private static let riseRate: Float = 34
    private static let fallRate: Float = 11
    private var heights = [Float](repeating: 0, count: SoundLevels.barCount)
    private var thinking: Float = 0
    private var last: Date?

    func advance(to now: Date, source: Source, levels: SoundLevels) -> [Float] {
        if let last, now.timeIntervalSince(last) > 0.3 { startOver() }
        let elapsed = Float(min(0.1, now.timeIntervalSince(last ?? now)))
        last = now
        let goal: Float = source == .thinking ? 1 : 0
        thinking += (goal - thinking) * (1 - exp(-elapsed * 9))
        let heard = levels.current
        let time = now.timeIntervalSinceReferenceDate
        for index in heights.indices {
            let position = Float(index) / Float(heights.count - 1)
            let live = Self.loudness(heard[index]) * Self.taper(position)
            let swell = Self.swell(position, at: time) * Self.taper(position)
            let target = live * (1 - thinking) + swell * thinking
            let rate = target > heights[index] ? Self.riseRate : Self.fallRate
            heights[index] += (target - heights[index]) * (1 - exp(-elapsed * rate))
        }
        return heights
    }

    private func startOver() {
        heights = [Float](repeating: 0, count: SoundLevels.barCount)
        thinking = 0
        last = nil
    }

    private static func loudness(_ sample: Float) -> Float {
        let decibels = 20 * log10(max(sample, 0.000_01))
        return pow(min(1, max(0, (decibels + 48) / 44)), 1.6)
    }

    private static func taper(_ position: Float) -> Float {
        let edge = min(1, min(position, 1 - position) / 0.14)
        return edge * edge * (3 - 2 * edge)
    }

    private static func swell(_ position: Float, at time: TimeInterval) -> Float {
        let phase = Float(time.truncatingRemainder(dividingBy: 1_000))
        let slow = sin(position * 7.5 + phase * 2.9)
        let quick = sin(position * 12.5 + phase * 4.1 + 1.3)
        return max(0.06, 0.34 + 0.3 * slow + 0.16 * quick)
    }
}
