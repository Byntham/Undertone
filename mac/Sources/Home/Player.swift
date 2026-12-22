import Desktop
import AVFoundation
import Observation

@MainActor
@Observable
final class Player: NSObject, AVAudioPlayerDelegate {
    private(set) var playing: UInt64?
    @ObservationIgnored private var audio: AVAudioPlayer?

    func toggle(_ take: UInt64, at url: URL) {
        let wasPlaying = playing == take
        stop()
        guard !wasPlaying else { return }
        do {
            let audio = try AVAudioPlayer(contentsOf: url)
            audio.delegate = self
            audio.play()
            self.audio = audio
            playing = take
        } catch {
            Log.note("recording could not be played: \(error.localizedDescription)")
        }
    }

    func stop() {
        audio?.stop()
        audio = nil
        playing = nil
    }

    nonisolated func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully: Bool) {
        Task { @MainActor in stop() }
    }
}
