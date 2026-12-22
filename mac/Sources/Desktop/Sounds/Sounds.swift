import AVFoundation

@MainActor
public final class Sounds {
    public enum Moment: CaseIterable, Sendable {
        case start, stop, finish, nothing, failure

        var tone: Tone {
            switch self {
            case .start:
                Tone(notes: [
                    .init(frequency: 392, start: 0, length: 0.18, loudness: 0.05),
                    .init(frequency: 523.3, start: 0.085, length: 0.26, loudness: 0.055),
                ])
            case .stop:
                Tone(notes: [.init(frequency: 392, start: 0, length: 0.14, loudness: 0.04)])
            case .finish:
                Tone(notes: [
                    .init(frequency: 392, start: 0, length: 0.18, loudness: 0.045),
                    .init(frequency: 293.7, start: 0.085, length: 0.32, loudness: 0.055),
                ])
            case .nothing:
                Tone(notes: [.init(frequency: 196, start: 0, length: 0.18, loudness: 0.06)])
            case .failure:
                Tone(notes: [
                    .init(frequency: 233.1, start: 0, length: 0.2, loudness: 0.065),
                    .init(frequency: 185, start: 0.15, length: 0.34, loudness: 0.065),
                ])
            }
        }
    }

    public var volume: Float = 1
    private var players: [Moment: AVAudioPlayer] = [:]

    private let isMuted: Bool

    public init(isMuted: Bool) {
        self.isMuted = isMuted
        for moment in Moment.allCases {
            do {
                let player = try AVAudioPlayer(data: moment.tone.wave())
                player.prepareToPlay()
                players[moment] = player
            } catch {
                Log.note("sound could not be loaded: \(error.localizedDescription)")
            }
        }
    }

    public func play(_ moment: Moment) {
        if isMuted { Log.note("sound \(moment)") }
        guard !isMuted, volume > 0, let player = players[moment] else { return }
        player.volume = volume
        player.currentTime = 0
        player.play()
    }
}
