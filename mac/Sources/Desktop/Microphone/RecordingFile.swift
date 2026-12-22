@preconcurrency import AVFoundation
import Synchronization

final class RecordingFile: Sendable {
    private struct State {
        var file: AVAudioFile?
        var samples: [Float] = []
        var peak: Float = 0
        var silentLead = 0
        var isIncomplete = false
        var converter: AVAudioConverter?
    }

    static let sampleRate = 16_000.0
    private static let faintestSignal: Float = 0.000_05
    private let state: Mutex<State>
    private let levels: SoundLevels
    private let format: AVAudioFormat
    private let url: URL
    private let onFirstSound: @Sendable () -> Void

    init(
        path: String, levels: SoundLevels, onFirstSound: @escaping @Sendable () -> Void
    ) throws {
        url = URL(filePath: path)
        let file = try Self.open(url)
        self.levels = levels
        self.onFirstSound = onFirstSound
        format = file.processingFormat
        state = Mutex(State(file: file))
    }

    private static func open(_ url: URL) throws -> AVAudioFile {
        let settings: [String: Any] = [
            AVFormatIDKey: kAudioFormatLinearPCM,
            AVSampleRateKey: sampleRate,
            AVNumberOfChannelsKey: 1,
            AVLinearPCMBitDepthKey: 16,
            AVLinearPCMIsFloatKey: false,
            AVLinearPCMIsBigEndianKey: false,
        ]
        return try AVAudioFile(
            forWriting: url, settings: settings,
            commonFormat: .pcmFormatFloat32, interleaved: false)
    }

    var hasSignal: Bool {
        state.withLock { $0.peak > Self.faintestSignal }
    }

    func append(_ samples: [Float], rate: Double) {
        state.withLock { state in
            guard let file = state.file, let input = Self.buffer(of: samples, rate: rate) else {
                return
            }
            if state.converter?.inputFormat != input.format {
                state.converter = AVAudioConverter(from: input.format, to: format)
            }
            guard let converter = state.converter, let output = convert(input, with: converter),
                let channel = output.floatChannelData?[0], output.frameLength > 0
            else { return }
            let heard = Array(UnsafeBufferPointer(start: channel, count: Int(output.frameLength)))
            state.samples += heard
            if state.peak <= Self.faintestSignal { state.silentLead = state.samples.count }
            let wasSilent = state.peak <= Self.faintestSignal
            state.peak = heard.reduce(state.peak) { max($0, abs($1)) }
            if wasSilent, state.peak > Self.faintestSignal { onFirstSound() }
            levels.hear(heard)
            do {
                try file.write(from: output)
            } catch {
                state.isIncomplete = true
                Log.note("recording could not be written: \(error.localizedDescription)")
            }
        }
    }

    var silentLeadMilliseconds: Int {
        state.withLock { Int(Double($0.silentLead) / Self.sampleRate * 1_000) }
    }

    func close() -> (samples: [Float], isSavedWhole: Bool) {
        state.withLock { state in
            state.file = nil
            let isSavedWhole = !state.isIncomplete || rewrite(state.samples)
            return (state.samples, isSavedWhole)
        }
    }

    private func rewrite(_ samples: [Float]) -> Bool {
        do {
            guard let whole = Self.buffer(of: samples, rate: Self.sampleRate) else { return false }
            let replacement = url.deletingLastPathComponent()
                .appending(path: "rewritten-\(url.lastPathComponent)")
            try Self.write(whole, to: replacement)
            _ = try FileManager.default.replaceItemAt(url, withItemAt: replacement)
            return true
        } catch {
            Log.note("the recording on disk is incomplete: \(error.localizedDescription)")
            return false
        }
    }

    private static func write(_ whole: AVAudioPCMBuffer, to url: URL) throws {
        try open(url).write(from: whole)
    }

    private static func buffer(of samples: [Float], rate: Double) -> AVAudioPCMBuffer? {
        let count = AVAudioFrameCount(samples.count)
        guard count > 0,
            let format = AVAudioFormat(standardFormatWithSampleRate: rate, channels: 1),
            let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: count),
            let channel = buffer.floatChannelData?[0]
        else { return nil }
        buffer.frameLength = count
        for (index, sample) in samples.enumerated() { channel[index] = sample }
        return buffer
    }

    private func convert(
        _ buffer: AVAudioPCMBuffer, with converter: AVAudioConverter
    ) -> AVAudioPCMBuffer? {
        let ratio = format.sampleRate / buffer.format.sampleRate
        let capacity = AVAudioFrameCount(Double(buffer.frameLength) * ratio) + 32
        guard let output = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: capacity) else {
            return nil
        }
        let source = OneBuffer(buffer)
        var failure: NSError?
        let status = converter.convert(to: output, error: &failure) { _, inputStatus in
            guard let next = source.take() else {
                inputStatus.pointee = .noDataNow
                return nil
            }
            inputStatus.pointee = .haveData
            return next
        }
        return status == .error ? nil : output
    }
}

private final class OneBuffer: @unchecked Sendable {
    private var buffer: AVAudioPCMBuffer?

    init(_ buffer: AVAudioPCMBuffer) {
        self.buffer = buffer
    }

    func take() -> AVAudioPCMBuffer? {
        defer { buffer = nil }
        return buffer
    }
}
