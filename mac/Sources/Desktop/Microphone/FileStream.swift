@preconcurrency import AVFoundation
import Clock

final class FileStream: SoundStream {
    private static let chunk = Duration.milliseconds(20)
    private let playing: Task<Void, Never>

    init(_ url: URL, receive: @escaping @Sendable ([Float], Double) -> Void) {
        playing = Task.detached {
            let (samples, rate) = Self.contents(of: url)
            let started = ContinuousClock.now
            var sent = 0
            while !Task.isCancelled {
                await pause(for: Self.chunk)
                let due = Int((ContinuousClock.now - started) / .seconds(1) * rate)
                receive((sent..<due).map { $0 < samples.count ? samples[$0] : 0 }, rate)
                sent = due
            }
        }
    }

    func stop() {
        playing.cancel()
    }

    private static func contents(of url: URL) -> ([Float], Double) {
        guard let file = try? AVAudioFile(forReading: url),
            let buffer = AVAudioPCMBuffer(
                pcmFormat: file.processingFormat, frameCapacity: AVAudioFrameCount(file.length)),
            (try? file.read(into: buffer)) != nil, let channel = buffer.floatChannelData?[0]
        else { return ([], RecordingFile.sampleRate) }
        let samples = Array(UnsafeBufferPointer(start: channel, count: Int(buffer.frameLength)))
        return (samples, file.processingFormat.sampleRate)
    }
}
