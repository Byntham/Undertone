import Bridge
import Design
import Desktop
import Library
import Preferences
import ServiceManagement
import SwiftUI

public struct SettingsPane: View {
    private let library: Library
    @Bindable private var preferences: Preferences
    private let updates: UpdateControls
    private let playSample: () -> Void
    @State private var opensAtLogin = SMAppService.mainApp.status == .enabled
    @State private var loginProblem: String?

    public init(
        library: Library, preferences: Preferences, updates: UpdateControls,
        playSample: @escaping () -> Void
    ) {
        self.library = library
        self.preferences = preferences
        self.updates = updates
        self.playSample = playSample
    }

    public var body: some View {
        Pane("Settings") {
            shortcuts
            models
            sound
            general
        }
        .task { await library.refreshProviders() }
    }

    private var shortcuts: some View {
        Card("Shortcuts") {
            shortcut(
                "Hold to talk", "Hold to record, release to finish. A quick tap keeps going.",
                \.hold)
            shortcut("Start and stop", "Press once to start, again to finish.", \.toggle)
            shortcut("Cancel", "Drops the recording or the transcription.", \.cancel)
        }
    }

    private static let shortcutNames: [(KeyPath<Choices, Shortcut?> & Sendable, String)] = [
        (\.hold, "Hold to talk"), (\.toggle, "Start and stop"), (\.cancel, "Cancel"),
    ]

    private func shortcut(
        _ title: String, _ detail: String,
        _ path: WritableKeyPath<Choices, Shortcut?> & Sendable
    ) -> some View {
        ShortcutRow(
            title: title, detail: detail, shortcut: $preferences.choices[dynamicMember: path]
        ) { recorded in
            Self.shortcutNames.first { name, _ in
                name != path && preferences.choices[keyPath: name] == recorded
            }?.1
        }
    }

    private var models: some View {
        Card("Models") {
            ModelPicker(
                title: "Main model", detail: "Only models that hear audio are listed.",
                library: library, allowsNone: false,
                choice: Binding(
                    get: { library.settings.primary },
                    set: { choice in
                        guard let choice else { return }
                        library.change { $0.primary = choice }
                    }))
            ModelPicker(
                title: "Backup model",
                detail: "Also gets the recording if the main one fails or is slow.",
                library: library, allowsNone: true,
                choice: Binding(
                    get: { library.settings.fallback },
                    set: { choice in library.change { $0.fallback = choice } }))
            ForEach(ProviderKind.all, id: \.self) { provider in
                Row(provider.name) { StatusBadge(status(of: provider)) }
            }
        }
    }

    private func status(of provider: ProviderKind) -> StatusBadge.Status {
        switch library.statuses[provider] {
        case nil: .checking
        case .ready: .good("Ready")
        case .unavailable(.signedOut): .bad("Run “\(provider.signInCommand)” in Terminal")
        case .unavailable(let failure): .bad(failure.message)
        }
    }

    private var sound: some View {
        Card("Sound") {
            Row("Microphone") {
                Picker("Microphone", selection: $preferences.choices.microphoneID) {
                    Text("System Default").tag(String?.none)
                    Divider()
                    ForEach(InputDevice.all()) { Text($0.name).tag(String?.some($0.id)) }
                }
                .labelsHidden().buttonSizing(.flexible).frame(width: 230)
            }
            Row("Sound effects") {
                HStack(spacing: 8) {
                    Image(systemName: "speaker.fill").foregroundStyle(.secondary)
                    Slider(value: $preferences.choices.soundVolume, in: 0...1) { isDragging in
                        if !isDragging { playSample() }
                    }
                    .frame(width: 170)
                    .accessibilityLabel("Sound effects volume")
                    Image(systemName: "speaker.wave.3.fill").foregroundStyle(.secondary)
                }
            }
        }
    }

    private var general: some View {
        Card("General") {
            Row("Appearance") {
                Picker("Appearance", selection: $preferences.choices.appearance) {
                    Text("System").tag(Appearance.system)
                    Text("Light").tag(Appearance.light)
                    Text("Dark").tag(Appearance.dark)
                }
                .pickerStyle(.segmented).labelsHidden().frame(width: 210)
            }
            Row("Recording window", detail: "Drag it anywhere while recording. It stays there.") {
                Button("Reset Position") { preferences.choices.windowSpots = [:] }
                    .disabled(preferences.choices.windowSpots.isEmpty)
            }
            Row(
                "Updates", detail: updates.problem ?? "This is version \(updates.version).",
                isWarning: updates.problem != nil
            ) {
                Button("Check Now", action: updates.check)
            }
            Row("Install updates automatically", detail: "When Undertone quits.") {
                Toggle("Install updates automatically", isOn: updates.installsAutomatically)
                    .toggleStyle(.switch).labelsHidden()
            }
            Row("Open at login", detail: loginProblem) {
                Toggle("Open at login", isOn: $opensAtLogin).toggleStyle(.switch).labelsHidden()
                    .onChange(of: opensAtLogin, setLogin)
            }
        }
    }

    private func setLogin(_: Bool, _ isOn: Bool) {
        guard isOn != (SMAppService.mainApp.status == .enabled) else { return }
        do {
            try isOn ? SMAppService.mainApp.register() : SMAppService.mainApp.unregister()
            loginProblem = nil
        } catch {
            loginProblem = error.localizedDescription
            opensAtLogin = SMAppService.mainApp.status == .enabled
        }
    }
}
