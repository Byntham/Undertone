import SwiftUI
import Desktop

struct Waveform: View {
    let levels: SoundLevels
    let source: WaveMotion.Source
    let isPaused: Bool
    @State private var motion = WaveMotion()

    var body: some View {
        TimelineView(.animation(minimumInterval: nil, paused: isPaused)) { timeline in
            Canvas { context, size in
                let heights = motion.advance(to: timeline.date, source: source, levels: levels)
                let pitch = size.width / CGFloat(heights.count)
                for (index, height) in heights.enumerated() {
                    let tall = max(2.5, size.height * CGFloat(height))
                    let bar = CGRect(
                        x: (CGFloat(index) + 0.5) * pitch - 1.25,
                        y: (size.height - tall) / 2, width: 2.5, height: tall)
                    context.fill(
                        Path(roundedRect: bar, cornerRadius: 1.25),
                        with: .color(.primary.opacity(0.34 + 0.66 * min(1, Double(height) * 1.7))))
                }
            }
        }
        .accessibilityHidden(true)
    }
}
