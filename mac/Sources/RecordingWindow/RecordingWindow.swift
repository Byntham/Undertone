import AppKit
import Bridge
import Clock
import Design
import Preferences
import SwiftUI
import Desktop

@MainActor
public final class RecordingWindow {
    private static let exit = Duration.milliseconds(240)
    private static let noticeLifetime = Duration.milliseconds(1_600)

    private let state = RecordingState()
    private let panel: FloatingPanel
    private let preferences: Preferences
    private let send: (Input) -> Void
    private let removal = Delay()
    private let notice = Delay()
    private var moves: (any NSObjectProtocol)?
    private var isPlacing = false

    public init(levels: SoundLevels, preferences: Preferences, send: @escaping (Input) -> Void) {
        self.preferences = preferences
        self.send = send
        let margin = RecordingView.margin * 2
        panel = FloatingPanel(
            content: RecordingView(state: state, levels: levels, send: send),
            size: CGSize(
                width: RecordingView.size.width + margin, height: RecordingView.size.height + margin
            )
        )
        panel.alphaValue = 0
        panel.ignoresMouseEvents = true
        panel.title = "Undertone Recording"
        moves = NotificationCenter.default.addObserver(
            forName: NSWindow.didMoveNotification, object: panel, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.rememberSpot() }
        }
        panel.orderFrontRegardless()
    }

    public func showSilence(_ hearsNothing: Bool) {
        guard state.hearsNothing != hearsNothing else { return }
        state.hearsNothing = hearsNothing
    }

    public func show(_ screen: Screen) {
        notice.cancel()
        if screen == .hidden {
            hide()
            return
        }
        state.bindings = preferences.choices.bindings
        if case .processing = screen { state.hearsNothing = false }
        if screen.startsRecording(after: state.screen) { state.recordingCount += 1 }
        if state.isVisible { state.screen = screen } else { appear(with: screen) }
        removal.cancel()
        if screen == .nothingHeard {
            notice.run(after: Self.noticeLifetime) { [send] in send(.noticeExpired) }
        }
    }

    private func appear(with screen: Screen) {
        place()
        withTransaction(\.disablesAnimations, true) {
            state.screen = screen
            state.hearsNothing = false
            state.isVisible = true
        }
        panel.alphaValue = 1
        panel.ignoresMouseEvents = false
        panel.orderFrontRegardless()
        withAnimation(.spring(duration: 0.24, bounce: 0.3)) { state.isSettled = true }
    }

    private func hide() {
        guard state.isVisible else { return }
        if state.screen == .holding {
            vanish()
            return
        }
        withAnimation(.easeOut(duration: 0.2)) {
            state.isVisible = false
            state.isSettled = false
        }
        panel.ignoresMouseEvents = true
        removal.run(after: Self.exit) { [panel, state] in
            panel.alphaValue = 0
            state.screen = .hidden
        }
    }

    private func vanish() {
        panel.alphaValue = 0
        panel.ignoresMouseEvents = true
        withTransaction(\.disablesAnimations, true) {
            state.isVisible = false
            state.isSettled = false
            state.screen = .hidden
        }
    }

    private func place() {
        guard let screen = NSScreen.main else { return }
        let area = screen.visibleFrame
        let spot = preferences.choices.windowSpots[screen.identity] ?? WindowSpot(x: 0.5, y: 0.1)
        let center = CGPoint(
            x: area.minX + area.width * spot.x, y: area.minY + area.height * spot.y)
        let half = CGSize(
            width: RecordingView.size.width / 2 + 8, height: RecordingView.size.height / 2 + 8)
        let kept = CGPoint(
            x: min(max(center.x, area.minX + half.width), area.maxX - half.width),
            y: min(max(center.y, area.minY + half.height), area.maxY - half.height))
        isPlacing = true
        defer { isPlacing = false }
        panel.setFrameOrigin(
            CGPoint(x: kept.x - panel.frame.width / 2, y: kept.y - panel.frame.height / 2))
    }

    private func rememberSpot() {
        guard !isPlacing, let screen = panel.screen else { return }
        let area = screen.visibleFrame
        preferences.choices.windowSpots[screen.identity] = WindowSpot(
            x: (panel.frame.midX - area.minX) / area.width,
            y: (panel.frame.midY - area.minY) / area.height)
    }
}

extension NSScreen {
    fileprivate var identity: String {
        let number = deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? UInt32 ?? 0
        guard let uuid = CGDisplayCreateUUIDFromDisplayID(number)?.takeRetainedValue() else {
            return String(number)
        }
        return CFUUIDCreateString(nil, uuid) as String
    }
}

extension Screen {
    private var isRecording: Bool {
        switch self {
        case .holding, .listening, .confirmingDiscard: true
        case .hidden, .processing, .nothingHeard, .failed: false
        }
    }

    fileprivate func startsRecording(after previous: Screen) -> Bool {
        isRecording && !previous.isRecording
    }
}
