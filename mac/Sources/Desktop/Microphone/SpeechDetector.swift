import AVFoundation
import SoundAnalysis

public enum SpeechDetector {
    private static let confident = 0.5
    private static let window = 0.975
    private static let padding = 0.5
    private static let chunk = 16_000

    @concurrent
    public static func warmUp() async {
        let hum = (0..<chunk).map { sin(Float($0) * 0.05) * 0.1 }
        _ = hearsSpeech(in: hum, sampleRate: Double(chunk))
    }

    static func hearsSpeech(in samples: [Float], sampleRate: Double) -> Bool {
        guard let peak = samples.lazy.map(abs).max(), peak > 0,
            let format = AVAudioFormat(standardFormatWithSampleRate: sampleRate, channels: 1)
        else { return false }
        let silence = [Float](repeating: 0, count: Int(sampleRate * padding))
        let gain = min(20, 0.5 / peak)
        let padded = silence + samples.map { $0 * gain } + silence
        do {
            let analyzer = SNAudioStreamAnalyzer(format: format)
            let request = try SNClassifySoundRequest(classifierIdentifier: .version1)
            request.windowDuration = CMTime(seconds: window, preferredTimescale: 16_000)
            request.overlapFactor = 0.75
            let observer = SpeechObserver(confident: confident)
            try analyzer.add(request, withObserver: observer)
            for start in stride(from: 0, to: padded.count, by: chunk) where !observer.heardSpeech {
                let slice = padded[start..<min(start + chunk, padded.count)]
                guard let buffer = buffer(of: slice, format: format) else { return true }
                analyzer.analyze(buffer, atAudioFramePosition: AVAudioFramePosition(start))
            }
            analyzer.completeAnalysis()
            return observer.heardSpeech
        } catch {
            Log.note("speech detection failed: \(error.localizedDescription)")
            return true
        }
    }

    private static func buffer(of samples: ArraySlice<Float>, format: AVAudioFormat)
        -> AVAudioPCMBuffer?
    {
        let count = AVAudioFrameCount(samples.count)
        guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: count),
            let channel = buffer.floatChannelData?[0]
        else { return nil }
        buffer.frameLength = count
        for (offset, sample) in samples.enumerated() { channel[offset] = sample }
        return buffer
    }
}

private final class SpeechObserver: NSObject, SNResultsObserving {
    private let confident: Double
    private(set) var heardSpeech = false

    init(confident: Double) {
        self.confident = confident
    }

    func request(_ request: SNRequest, didProduce result: SNResult) {
        let sounds = result as? SNClassificationResult
        let speech = sounds?.classification(forIdentifier: "speech")?.confidence ?? 0
        if speech >= confident { heardSpeech = true }
    }
}
