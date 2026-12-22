import Bridge
import Design
import Library
import SwiftUI

public struct VocabularyPane: View {
    private let library: Library
    @State private var word = ""
    @State private var from = ""
    @State private var to = ""
    @FocusState private var isHeardFocused: Bool

    public init(library: Library) {
        self.library = library
    }

    public var body: some View {
        Pane("Vocabulary") {
            Card("Words") {
                Row("Names and terms", detail: "Undertone spells these the way you write them.") {
                    HStack {
                        TextField("Add a word", text: $word).frame(width: 170).onSubmit(addWord)
                        Button("Add", action: addWord).fixedSize().disabled(trimmed(word).isEmpty)
                    }
                    .textFieldStyle(.roundedBorder)
                }
                ForEach(words, id: \.self) { entry in
                    line(entry) { Text(entry.label) }
                }
            }
            Card("Replacements") {
                Row("Always swap", detail: "Changes exact words after transcription.") {
                    HStack {
                        TextField("Heard", text: $from).focused($isHeardFocused).frame(width: 100)
                        Image(systemName: "arrow.right").foregroundStyle(.tertiary)
                        TextField("Written", text: $to).frame(width: 100).onSubmit(addReplacement)
                        Button("Add", action: addReplacement).fixedSize()
                            .disabled(trimmed(from).isEmpty || trimmed(to).isEmpty)
                    }
                    .textFieldStyle(.roundedBorder)
                }
                ForEach(replacements, id: \.self) { entry in
                    line(entry) { Text(entry.label) }
                }
            }
        }
    }

    private func line(_ entry: Entry, @ViewBuilder label: () -> some View) -> some View {
        HStack {
            label().font(.system(size: 13)).textSelection(.enabled)
            Spacer()
            Button("Remove \(entry.label)", systemImage: "xmark") {
                library.change { $0.vocabulary.removeAll { $0 == entry } }
            }
            .labelStyle(.iconOnly).buttonStyle(.borderless)
        }
    }

    private var words: [Entry] {
        library.settings.vocabulary.filter { if case .word = $0 { true } else { false } }
    }

    private var replacements: [Entry] {
        library.settings.vocabulary.filter { if case .replacement = $0 { true } else { false } }
    }

    private func addWord() {
        add(.word(trimmed(word)), unless: trimmed(word).isEmpty)
        word = ""
    }

    private func addReplacement() {
        guard !trimmed(from).isEmpty, !trimmed(to).isEmpty else { return }
        add(.replacement(from: trimmed(from), to: trimmed(to)), unless: false)
        from = ""
        to = ""
        isHeardFocused = true
    }

    private func add(_ entry: Entry, unless isEmpty: Bool) {
        guard !isEmpty else { return }
        library.change { settings in
            settings.vocabulary.removeAll { $0 == entry }
            settings.vocabulary.insert(entry, at: 0)
        }
    }

    private func trimmed(_ text: String) -> String {
        text.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

extension Entry {
    fileprivate var label: String {
        switch self {
        case .word(let word): word
        case .replacement(let from, let to): "\(from)  →  \(to)"
        }
    }
}
