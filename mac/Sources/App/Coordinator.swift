import AppKit
import Bridge
import Desktop
import Library
import MenuBar
import Preferences
import RecordingWindow
import Toast
import Updates

@MainActor
final class Coordinator: EffectHandler {
    let engine: Engine
    let library: Library
    let preferences: Preferences
    let hotkeys: HotkeyListener
    let updates: Updates
    let sounds: Sounds
    let paster: Paster
    private let recorder: Recorder
    private var onlyCopied = false
    private var attention = Attention.idle
    private let toast = Toast()
    private let recordingWindow: RecordingWindow
    private let menuBar: MenuBar

    init(
        engine: Engine, preferences: Preferences, updates: Updates,
        surroundings: Surroundings, perform: @escaping (MenuBar.Command) -> Void
    ) {
        self.engine = engine
        self.preferences = preferences
        self.updates = updates
        sounds = Sounds(isMuted: surroundings.isTestCopy)
        paster = Paster(into: surroundings.destination)
        recorder = Recorder(source: surroundings.microphone)
        library = Library(engine: engine)
        hotkeys = HotkeyListener(bindings: preferences.choices.bindings)
        recordingWindow = RecordingWindow(levels: recorder.levels, preferences: preferences) {
            engine.send(input: $0)
        }
        menuBar = MenuBar(
            preferences: preferences,
            updateTitle: { [updates] in
                updates.available.map { "Update to Undertone \($0)…" } ?? "Check for Updates…"
            },
            perform: perform)
        hotkeys.onAction = { engine.send(input: $0.input) }
        recorder.onEvent = { [weak self] in self?.receive($0) }
        updates.isDictating = { [weak self] in self?.isDictating ?? false }
        paster.onIdle = { [updates] in updates.dictationEnded() }
        paster.onUndelivered = { [toast] in toast.show(.copied) }
        applyPreferences()
        Task { await SpeechDetector.warmUp() }
    }

    func applyPreferences() {
        withObservationTracking {
            let choices = preferences.choices
            hotkeys.use(choices.bindings)
            sounds.volume = Float(choices.soundVolume)
            NSApp.appearance =
                switch choices.appearance {
                case .system: nil
                case .light: NSAppearance(named: .aqua)
                case .dark: NSAppearance(named: .darkAqua)
                }
        } onChange: { [weak self] in
            DispatchQueue.main.async { self?.applyPreferences() }
        }
    }

    func startRecorder(take: UInt64, path: String) {
        recorder.start(take: take, path: path, deviceID: preferences.choices.microphoneID)
    }

    func finishRecorder() {
        recorder.finish()
    }

    func discardRecorder() {
        recorder.discard()
    }

    private func receive(_ event: Recorder.Event) {
        switch event {
        case .ready(let take): engine.recorderReady(take: take)
        case .finished(let recording): deliver(recording)
        case .failed(let take): engine.recorderFailed(take: take)
        case .discarded(let take): engine.recorderDiscarded(take: take)
        case .lostDevice(let take):
            if recorder.isRecording(take) { engine.send(input: .stopClicked) }
        case .hearsSound(let hearsSound): recordingWindow.showSilence(!hearsSound)
        }
    }

    private var isDictating: Bool { attention != .idle || paster.isBusy }

    private func deliver(_ recording: Recording) {
        if !recording.isSavedWhole { toast.show(.partlySaved) }
        Task { [engine] in
            let heardSpeech = await recording.hasSpeech()
            engine.recorderFinished(
                recorded: Recorded(
                    take: recording.take,
                    lengthMilliseconds: recording.milliseconds,
                    heardSpeech: heardSpeech))
        }
    }

    func paste(take: UInt64, text: String) {
        paster.paste(text) { [weak self] outcome in
            guard let self else { return }
            switch outcome {
            case .pasted(let app):
                onlyCopied = false
                Log.note("pasted into \(app)")
                engine.pastedInto(take: take, app: app)
            case .copied:
                onlyCopied = true
                Log.note("copied, nowhere to paste")
                toast.show(.copied)
            }
        }
    }

    func show(_ screen: Screen) {
        Log.note("screen \(screen)")
        recordingWindow.show(screen)
        menuBar.show(screen)
        attention = screen.attention
        hotkeys.pay(attention)
        updates.dictationEnded()
    }

    func play(_ cue: Cue) {
        if cue == .finish, onlyCopied { return }
        sounds.play(cue.moment)
        if cue == .finish, attention == .idle { menuBar.showFinished() }
    }

    func historyChanged() {
        library.refreshDictations()
    }
}

extension HotkeyAction {
    fileprivate var input: Input {
        switch self {
        case .holdPressed: .holdPressed
        case .holdReleased: .holdReleased
        case .holdCombined: .holdCombined
        case .togglePressed: .togglePressed
        case .cancelPressed: .escapePressed
        case .confirmPressed: .returnPressed
        }
    }
}

extension Screen {
    fileprivate var attention: Attention {
        switch self {
        case .hidden: .idle
        case .confirmingDiscard: .confirming
        case .holding, .listening, .processing, .nothingHeard, .failed: .active
        }
    }
}

extension Cue {
    fileprivate var moment: Sounds.Moment {
        switch self {
        case .start: .start
        case .stop: .stop
        case .finish: .finish
        case .nothing: .nothing
        case .failure: .failure
        }
    }
}
