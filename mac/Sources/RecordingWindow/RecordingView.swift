import Bridge
import Design
import Library
import SwiftUI
import Desktop

@MainActor
@Observable
final class RecordingState {
    var screen = Screen.hidden
    var isVisible = false
    var isSettled = false
    var hearsNothing = false
    var recordingCount = 0
    var bindings = HotkeyBindings(hold: nil, toggle: nil, cancel: nil)
}

struct RecordingView: View {
    static let size = CGSize(width: 392, height: 108)
    static let margin: CGFloat = 32

    let state: RecordingState
    let levels: SoundLevels
    let send: (Input) -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(spacing: 0) {
            stage.frame(maxWidth: .infinity, maxHeight: .infinity)
            footer
        }
        .frame(width: Self.size.width, height: Self.size.height)
        .modifier(FloatingCard(cornerRadius: 26))
        .scaleEffect(state.isSettled || reduceMotion ? 1 : 0.97)
        .blur(radius: state.isVisible || reduceMotion ? 0 : 9)
        .opacity(state.isVisible ? 1 : 0)
        .gesture(WindowDragGesture())
        .allowsWindowActivationEvents(true)
        .padding(Self.margin)
        .animation(.smooth(duration: 0.22), value: state.screen)
        .animation(.smooth(duration: 0.22), value: state.hearsNothing)
    }

    @ViewBuilder private var stage: some View {
        ZStack {
            Waveform(
                levels: levels, source: isThinking ? .thinking : .microphone,
                isPaused: !state.isVisible
            )
            .id(state.recordingCount)
            .frame(height: 46)
            .padding(.horizontal, 22)
            .opacity(message == nil ? 1 : 0.12)
            .blur(radius: message == nil ? 0 : 5)
            if let message {
                Text(message)
                    .font(.system(size: 15, weight: .semibold))
                    .transition(.blurReplace)
                    .id(message)
            }
        }
        .padding(.top, 6)
    }

    private var footer: some View {
        HStack(spacing: 6) {
            Logo().fill(.secondary).frame(width: 15, height: 15)
            if let status {
                Text(status)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .id(status)
                    .transition(Self.swap)
            }
            Spacer(minLength: 4)
            HStack(spacing: 6) { buttons }.id(state.screen).transition(Self.swap)
        }
        .font(.system(size: 12.5, weight: .medium))
        .padding(.leading, 18)
        .padding(.trailing, 10)
        .frame(height: 38)
        .background(alignment: .top) { Divider().opacity(0.6) }
    }

    private static let swap = AnyTransition.asymmetric(
        insertion: .opacity.animation(.easeOut(duration: 0.14).delay(0.07)),
        removal: .opacity.animation(.easeIn(duration: 0.06)))

    private var status: String? {
        switch state.screen {
        case .processing(let backup): backup ? "Trying the backup model" : "Transcribing"
        case .holding, .listening, .hidden, .confirmingDiscard, .nothingHeard, .failed: nil
        }
    }

    private func stopShortcut(_ trigger: Trigger) -> Shortcut? {
        switch trigger {
        case .hold: state.bindings.hold
        case .toggle: state.bindings.toggle
        }
    }

    @ViewBuilder private var buttons: some View {
        switch state.screen {
        case .hidden: EmptyView()
        case .holding:
            hint("Release to stop", state.bindings.hold, .stopClicked)
            hint("Cancel", state.bindings.cancel, .cancelClicked)
        case .listening(let trigger):
            hint("Stop", stopShortcut(trigger), .stopClicked)
            hint("Cancel", state.bindings.cancel, .cancelClicked)
        case .confirmingDiscard:
            hint("Discard", .chord(Chord(keyCode: 36, flags: [])), .returnPressed)
            hint("Keep recording", state.bindings.cancel, .cancelClicked)
        case .processing:
            hint("Cancel", state.bindings.cancel, .cancelClicked)
        case .nothingHeard:
            hint("Close", state.bindings.cancel, .cancelClicked)
        case .failed(_, let canRetry):
            if canRetry { hint("Try again", nil, .retryClicked) }
            hint("Close", state.bindings.cancel, .cancelClicked)
        }
    }

    private func hint(_ title: String, _ shortcut: Shortcut?, _ input: Input) -> some View {
        Button {
            send(input)
        } label: {
            HStack(spacing: 6) {
                Text(title)
                if let shortcut { Keycaps(shortcut, size: .small) }
            }
        }
        .buttonStyle(HintStyle())
    }

    private var isThinking: Bool {
        if case .processing = state.screen { true } else { false }
    }

    private var message: String? {
        switch state.screen {
        case .confirmingDiscard: "Discard this recording?"
        case .nothingHeard: "Didn’t hear anything"
        case .failed(let failure, _): failure.message
        case .holding, .listening: state.hearsNothing ? "No sound from the microphone" : nil
        case .hidden, .processing: nil
        }
    }
}

private struct HintStyle: ButtonStyle {
    @State private var isHovered = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .foregroundStyle(isHovered ? .primary : .secondary)
            .padding(.horizontal, 7)
            .frame(height: 28)
            .background(.primary.opacity(isHovered ? 0.07 : 0), in: .rect(cornerRadius: 9))
            .opacity(configuration.isPressed ? 0.6 : 1)
            .contentShape(.rect)
            .onHover { isHovered = $0 }
            .animation(.easeOut(duration: 0.12), value: isHovered)
    }
}
