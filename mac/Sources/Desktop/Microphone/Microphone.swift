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
        let stream: any SoundStream
        let file: RecordingFile
        let device: String
        let started: ContinuousClock.Instant
    }

    nonisolated let levels = SoundLevels()
    private let source: SoundSource
    private var session: Session?

    init(source: SoundSource) {
        self.source = source
    }

    func start(
        take: UInt64, path: String, deviceID: String?,
        onFirstSound: @escaping @Sendable () -> Void, onLoss: @escaping @Sendable () -> Void
    ) throws {
        discard()
        let started = ContinuousClock.now
        let make = try stream(from: deviceID, onLoss: onLoss)
        let file = try RecordingFile(path: path, levels: levels, onFirstSound: onFirstSound)
        let stream = try make.open { samples, rate in file.append(samples, rate: rate) }
        session = Session(
            take: take, stream: stream, file: file, device: make.name, started: started)
    }

    private func stream(
        from deviceID: String?, onLoss: @escaping @Sendable () -> Void
    ) throws -> (name: String, open: (@escaping InputStream.Receive) throws -> any SoundStream) {
        switch source {
        case .file(let url):
            return ("recording", { FileStream(url, receive: $0) })
        case .device:
            let chosen = deviceID.flatMap { id in InputDevice.all().first { $0.id == id } }
            guard let device = chosen ?? InputDevice.systemDefault() else {
                throw MicrophoneError.unavailable
            }
            return (
                device.name,
                { try InputStream(device: device.deviceID, receive: $0, onLoss: onLoss) }
            )
        }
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
