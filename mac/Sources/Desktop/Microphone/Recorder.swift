import Clock
import Foundation

@MainActor
public final class Recorder {
    public enum Event: Sendable {
        case ready(take: UInt64)
        case finished(Recording)
        case failed(take: UInt64)
        case discarded(take: UInt64)
        case lostDevice(take: UInt64)
        case hearsSound(Bool)
    }

    private enum Command {
        case start(take: UInt64, path: String, deviceID: String?)
        case finish
        case discard
    }

    private static let timeToHearSomething = Duration.milliseconds(700)
    private static let lastSyllable = Duration.milliseconds(80)
    private static let timeToRecover = Duration.milliseconds(150)

    public var onEvent: (Event) -> Void = { _ in }
    public var levels: SoundLevels { microphone.levels }
    private let microphone: Microphone
    private let silenceCheck = Delay()
    private var current: UInt64?
    private let commands: AsyncStream<Command>.Continuation

    public init(source: SoundSource) {
        microphone = Microphone(source: source)
        let (stream, commands) = AsyncStream.makeStream(of: Command.self)
        self.commands = commands
        Task { [weak self] in
            for await command in stream { await self?.carryOut(command) }
        }
    }

    public func start(take: UInt64, path: String, deviceID: String?) {
        commands.yield(.start(take: take, path: path, deviceID: deviceID))
    }

    public func finish() {
        commands.yield(.finish)
    }

    public func discard() {
        commands.yield(.discard)
    }

    private func carryOut(_ command: Command) async {
        silenceCheck.cancel()
        current = nil
        switch command {
        case .start(let take, let path, let deviceID):
            current = take
            await start(take, path, deviceID)
        case .finish:
            await pause(for: Self.lastSyllable)
            guard let recording = await microphone.finish() else { return }
            let hasAudio = recording.milliseconds > 0
            onEvent(hasAudio ? .finished(recording) : .failed(take: recording.take))
        case .discard:
            if let recording = await microphone.finish() {
                onEvent(.discarded(take: recording.take))
            }
        }
    }

    private func start(_ take: UInt64, _ path: String, _ deviceID: String?) async {
        do {
            try await microphone.start(
                take: take, path: path, deviceID: deviceID,
                onFirstSound: { [weak self] in
                    Task { @MainActor in self?.onEvent(.ready(take: take)) }
                },
                onLoss: { [weak self] in
                    Task { @MainActor in self?.onEvent(.lostDevice(take: take)) }
                })
        } catch {
            Log.note("microphone could not start: \(error)")
            onEvent(.failed(take: take))
            return
        }
        watchForSilence(take, after: Self.timeToHearSomething)
    }

    public func isRecording(_ take: UInt64) -> Bool {
        current == take
    }

    private func watchForSilence(_ take: UInt64, after wait: Duration) {
        silenceCheck.run(after: wait) { [weak self] in
            Task { await self?.checkForSilence(take) }
        }
    }

    private func checkForSilence(_ take: UInt64) async {
        let hearsSound = await microphone.hasSignal(for: take)
        onEvent(.hearsSound(hearsSound))
        if !hearsSound { watchForSilence(take, after: Self.timeToRecover) }
    }
}
