import Bridge
import Design
import SwiftUI

struct DictationRow: View {
    struct Actions {
        let copy: () -> Void
        let play: () -> Void
        let transcribeAgain: () -> Void
        let delete: () -> Void
    }

    let dictated: Dictated
    let now: Date
    let isPlaying: Bool
    let isTranscribing: Bool
    let actions: Actions
    @State private var isHovered = false
    @State private var isExpanded = false
    @State private var justCopied = false

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack(alignment: .firstTextBaseline, spacing: 12) {
                words
                    .font(.system(size: 13))
                    .foregroundStyle(dictated.text == nil ? .secondary : .primary)
                    .lineLimit(isExpanded ? nil : 2)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Image(systemName: "chevron.right")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(.tertiary)
                    .rotationEffect(.degrees(isExpanded ? 90 : 0))
                    .accessibilityLabel(isExpanded ? "Show less" : "Show all")
            }
            HStack(spacing: 5) {
                Text(details).lineLimit(1)
                Spacer()
                controls
            }
            .font(.system(size: 11.5))
            .foregroundStyle(.secondary)
            .frame(height: 22)
        }
        .contentShape(.rect)
        .onTapGesture { withAnimation(.smooth(duration: 0.2)) { isExpanded.toggle() } }
        .onHover {
            isHovered = $0
            if !$0 { justCopied = false }
        }
    }

    @ViewBuilder private var words: some View {
        let text = Text(dictated.text ?? explanation)
        if isExpanded { text.textSelection(.enabled) } else { text }
    }

    @ViewBuilder private var controls: some View {
        if isTranscribing {
            ProgressView().controlSize(.small)
        }
        HStack(spacing: 2) {
            icon(isPlaying ? "Stop" : "Play", isPlaying ? "stop.fill" : "play.fill", actions.play)
            icon("Transcribe Again", "arrow.clockwise", actions.transcribeAgain)
                .disabled(isTranscribing)
            icon("Delete", "trash", actions.delete)
            icon("Copy", justCopied ? "checkmark" : "doc.on.doc") {
                actions.copy()
                justCopied = true
            }
            .disabled(dictated.text == nil)
        }
        .opacity(isHovered || isExpanded || isPlaying || dictated.text == nil ? 1 : 0.45)
    }

    private func icon(_ title: String, _ symbol: String, _ action: @escaping () -> Void)
        -> some View
    {
        Button(title, systemImage: symbol, action: action)
            .labelStyle(.iconOnly)
            .buttonStyle(.borderless)
            .frame(width: 24, height: 22)
            .contentTransition(.symbolEffect(.replace))
            .help(title)
    }

    private var explanation: String {
        switch dictated.outcome {
        case .cancelled: "Cancelled"
        case .failed: "Couldn’t be transcribed"
        case .nothingHeard: "No speech heard"
        case .transcribed, .unfinished: "Not transcribed yet"
        }
    }

    private func age(of recorded: Date) -> String {
        guard now.timeIntervalSince(recorded) >= 60 else { return "just now" }
        return RelativeDateTimeFormatter().localizedString(for: recorded, relativeTo: now)
    }

    private var details: String {
        let recorded = Date(
            timeIntervalSince1970: Double(dictated.recordedAtMilliseconds) / 1_000)
        let length = Duration.milliseconds(Int64(dictated.lengthMilliseconds))
        return [
            dictated.app,
            age(of: recorded),
            length.formatted(.units(allowed: [.minutes, .seconds], width: .narrow)),
        ]
        .compactMap(\.self).filter { !$0.isEmpty }.joined(separator: "  ·  ")
    }
}
