import Bridge
import Design
import Desktop
import Library
import Preferences
import SwiftUI

public struct Home: View {
    private let library: Library
    private let preferences: Preferences
    private let copy: (String) -> Void
    @State private var player = Player()
    @State private var search = ""

    public init(library: Library, preferences: Preferences, copy: @escaping (String) -> Void) {
        self.library = library
        self.preferences = preferences
        self.copy = copy
    }

    public var body: some View {
        Pane("Home") {
            summary
            if let problem = library.problem {
                Label(problem, systemImage: "exclamationmark.triangle.fill")
                    .font(.system(size: 12)).foregroundStyle(.orange)
            }
            if library.dictations.isEmpty, library.deleted == nil { empty } else { dictations }
        }
        .overlay(alignment: .bottom) { undo }
        .animation(.smooth(duration: 0.25), value: library.deleted?.take)
        .onDisappear { player.stop() }
    }

    @ViewBuilder private var undo: some View {
        if library.deleted != nil {
            HStack(spacing: 14) {
                Text("Dictation deleted")
                Button("Undo", action: library.undoDelete).keyboardShortcut("z")
            }
            .font(.system(size: 13, weight: .medium))
            .padding(.leading, 16).padding(.trailing, 8).padding(.vertical, 8)
            .background(.regularMaterial, in: .capsule)
            .overlay { Capsule().strokeBorder(.primary.opacity(0.1)) }
            .shadow(color: .black.opacity(0.2), radius: 10, y: 4)
            .padding(.bottom, 20)
            .transition(.move(edge: .bottom).combined(with: .opacity))
        }
    }

    private var summary: some View {
        HStack(spacing: 0) {
            fact("Shortcut") {
                if let hold = preferences.choices.hold {
                    Text("Hold")
                    Keycaps(hold)
                    Text("to talk")
                } else if let toggle = preferences.choices.toggle {
                    Text("Press")
                    Keycaps(toggle)
                } else {
                    Text("Not set")
                }
            }
            fact("Microphone") { Text(microphone).lineLimit(1) }
            fact("Model") { Text(model).lineLimit(1) }
        }
        .padding(.vertical, 14)
        .background(.primary.opacity(0.045), in: .rect(cornerRadius: 14))
        .overlay { RoundedRectangle(cornerRadius: 14).strokeBorder(.primary.opacity(0.07)) }
    }

    private func fact(_ title: String, @ViewBuilder value: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            Text(title).font(.system(size: 11.5, weight: .medium)).foregroundStyle(.secondary)
            HStack(spacing: 6) { value() }
                .font(.system(size: 13, weight: .medium))
                .frame(height: 24)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 16)
    }

    private var dictations: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Dictations").font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(.secondary)
                Spacer()
                TextField("Search", text: $search).textFieldStyle(.roundedBorder).frame(width: 180)
            }
            .padding(.leading, 4)
            if found.isEmpty {
                Text("No dictations match “\(search)”.").foregroundStyle(.secondary).padding(
                    .top, 20
                )
                .frame(maxWidth: .infinity)
            } else {
                TimelineView(.everyMinute) { timeline in
                    Card { ForEach(found, id: \.take) { row($0, now: timeline.date) } }
                }
            }
            Text("Recordings stay on this Mac and are deleted after 7 days.")
                .font(.system(size: 11.5)).foregroundStyle(.tertiary).padding(.leading, 4)
        }
    }

    private func row(_ dictated: Dictated, now: Date) -> some View {
        DictationRow(
            dictated: dictated,
            now: now,
            isPlaying: player.playing == dictated.take,
            isTranscribing: library.transcribingAgain.contains(dictated.take),
            actions: .init(
                copy: { copy(dictated.text ?? "") },
                play: { player.toggle(dictated.take, at: library.recording(of: dictated)) },
                transcribeAgain: { Task { await library.transcribeAgain(dictated) } },
                delete: { library.delete(dictated) }
            ))
    }

    private var empty: some View {
        VStack(spacing: 10) {
            Logo().fill(.tertiary).frame(width: 38, height: 38)
            Text("Nothing dictated yet").font(.system(size: 14, weight: .semibold))
            Text("Put the cursor where you want text, then use your shortcut and talk.")
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 70)
    }

    private var found: [Dictated] {
        guard !search.isEmpty else { return library.dictations }
        return library.dictations.filter {
            $0.text?.localizedCaseInsensitiveContains(search) ?? false
        }
    }

    private var microphone: String {
        let chosen = InputDevice.all().first { $0.id == preferences.choices.microphoneID }
        return (chosen ?? InputDevice.systemDefault())?.name ?? "None found"
    }

    private var model: String {
        library.name(of: library.settings.primary.model, from: library.settings.primary.provider)
    }
}
