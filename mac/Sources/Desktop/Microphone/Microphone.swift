import Foundation

public enum MicrophoneError: Error {
    case unavailable
}

public struct Recording: Sendable {
    public let take: UInt64
    public let isSavedWhole: Bool
    let samples: [Float]

    public var milliseconds: UInt64 {
        UInt64(Double(samples.count) / RecordingFile.sampleRate * 1_000)
    }

    @concurrent
    public func hasSpeech() async -> Bool {
        SpeechDetector.hearsSpeech(in: samples, sampleRate: RecordingFile.sampleRate)
    }
}

actor Microphone {
    private struct Session {
        let take: UInt64
        let stream: InputStream
        let file: RecordingFile
        let device: String
        let started: ContinuousClock.Instant
    }

    nonisolated let levels = SoundLevels()
    private var session: Session?

    func start(
        take: UInt64, path: String, deviceID: String?,
        onFirstSound: @escaping @Sendable () -> Void, onLoss: @escaping @Sendable () -> Void
    ) throws {
        discard()
        let started = ContinuousClock.now
        let chosen = deviceID.flatMap { id in InputDevice.all().first { $0.id == id } }
        guard let device = chosen ?? InputDevice.systemDefault() else {
            throw MicrophoneError.unavailable
        }
        let file = try RecordingFile(path: path, levels: levels, onFirstSound: onFirstSound)
        let stream = try InputStream(
            device: device.deviceID,
            receive: { samples, rate in file.append(samples, rate: rate) },
            onLoss: onLoss)
        session = Session(
            take: take, stream: stream, file: file, device: device.name, started: started)
    }

    func hasSignal(for take: UInt64) -> Bool {
        guard let session, session.take == take else { return true }
        return session.file.hasSignal
    }

    func finish() -> Recording? {
        guard let session else { return nil }
        self.session = nil
        let held = ContinuousClock.now - session.started
        levels.clear()
        let saved = session.file.close()
        let recording = Recording(
            take: session.take, isSavedWhole: saved.isSavedWhole, samples: saved.samples)
        Log.note(
            """
            microphone \(session.device): held \(held / .milliseconds(1)) ms, \
            saved \(recording.milliseconds) ms, silent for the first \
            \(session.file.silentLeadMilliseconds) ms
            """)
        Task.detached { [stream = session.stream] in stream.stop() }
        return recording
    }

    func discard() {
        _ = finish()
    }
}
