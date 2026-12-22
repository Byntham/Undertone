import Bridge
import Design
import Library
import SwiftUI

struct ModelPicker: View {
    let title: String
    let detail: String
    let library: Library
    let allowsNone: Bool
    @Binding var choice: ModelChoice?

    var body: some View {
        Row(title, detail: detail) {
            HStack(spacing: 8) {
                Picker("Model", selection: model) {
                    if allowsNone {
                        Text("None").tag(Key?.none)
                        Divider()
                    }
                    ForEach(ProviderKind.all, id: \.self) { provider in
                        Section(provider.name) {
                            ForEach(options(for: provider), id: \.self) { key in
                                Text(name(of: key)).tag(Key?.some(key))
                            }
                        }
                    }
                }
                .buttonSizing(.flexible).frame(width: 164)
                Picker("Reasoning", selection: reasoning) {
                    ForEach(levels, id: \.self) { Text("\($0.capitalized) reasoning").tag($0) }
                }
                .buttonSizing(.flexible).frame(width: 142)
                .disabled(choice == nil)
            }
            .labelsHidden()
        }
    }

    private struct Key: Hashable {
        let provider: ProviderKind
        let model: String
    }

    private var model: Binding<Key?> {
        Binding(
            get: { choice.map { Key(provider: $0.provider, model: $0.model) } },
            set: { key in
                choice = key.map { key in
                    let levels = known(key)?.reasoningLevels ?? []
                    let kept = choice?.reasoning ?? "low"
                    let level = levels.contains(kept) ? kept : levels.first ?? kept
                    return ModelChoice(provider: key.provider, model: key.model, reasoning: level)
                }
            })
    }

    private var reasoning: Binding<String> {
        Binding(
            get: { choice?.reasoning ?? "low" },
            set: { level in choice?.reasoning = level })
    }

    private var levels: [String] {
        guard let choice else { return ["low"] }
        let known = known(Key(provider: choice.provider, model: choice.model))
        return known?.reasoningLevels ?? [choice.reasoning]
    }

    private func options(for provider: ProviderKind) -> [Key] {
        let offered = library.statuses[provider]?.models.map(\.id) ?? []
        let current = choice.flatMap { $0.provider == provider ? $0.model : nil }
        let missing = [current].compactMap(\.self).filter { !offered.contains($0) }
        return (offered + missing).map { Key(provider: provider, model: $0) }
    }

    private func known(_ key: Key) -> Model? {
        library.statuses[key.provider]?.models.first { $0.id == key.model }
    }

    private func name(of key: Key) -> String {
        library.name(of: key.model, from: key.provider)
    }
}
