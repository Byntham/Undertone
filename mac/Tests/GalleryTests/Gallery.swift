import AppKit
import Bridge
import Design
import Desktop
import Foundation
import Library
import Preferences
import SettingsPane
import SwiftUI
import Testing
import VocabularyPane
import Welcome

@testable import Home
@testable import RecordingWindow

private final class SilentShell: Shell {
    func startRecorder(take: UInt64, path: String) {}
    func finishRecorder(take: UInt64) {}
    func discardRecorder(take: UInt64) {}
    func paste(take: UInt64, text: String) {}
    func show(screen: Screen) {}
    func play(cue: Cue) {}
    func historyChanged() {}
}

@MainActor
private struct Gallery {
    let output: URL
    let library: Library
    let preferences: Preferences

    init(output: URL) throws {
        self.output = output
        let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        let engine = try Engine(
            folder: folder.path(percentEncoded: false), tools: folder.path(percentEncoded: false),
            shell: SilentShell())
        for (take, text) in Self.samples.enumerated() {
            engine.recorderFinished(
                recorded: Recorded(
                    take: UInt64(take + 1), lengthMilliseconds: 4_200, heardSpeech: true))
            try Self.write(text, take: take + 1, in: folder)
        }
        library = Library(engine: engine)
        library.change {
            $0.vocabulary = [
                .word("Undertone"), .word("Tailscale"),
                .replacement(from: "jason", to: "JSON"),
            ]
        }
        preferences = Preferences(defaults: try #require(UserDefaults(suiteName: "Gallery")))
        preferences.choices = Choices()
    }

    private static let samples = [
        "Can you move the design review to Thursday afternoon?",
        """
        For the Undertone rewrite, I want the core in Rust and the Mac app in Swift. Holding the \
        hotkey should record until I let go, and a quick tap should keep it recording. Then paste \
        it wherever the cursor is, and put my clipboard back the way it was.
        """,
        "Thanks, that works for me.",
    ]

    private static func write(_ text: String, take: Int, in folder: URL) throws {
        let file = folder.appending(path: "history/\(take).json")
        let data = try Data(contentsOf: file)
        var fields = try #require(
            try JSONSerialization.jsonObject(with: data) as? [String: Any])
        fields["text"] = text
        fields["app"] = "Notes"
        try JSONSerialization.data(withJSONObject: fields).write(to: file)
    }

    func draw(_ name: String, size: CGSize, _ view: some View) throws {
        for (suffix, look) in [("light", NSAppearance.Name.aqua), ("dark", .darkAqua)] {
            let window = NSWindow(
                contentRect: CGRect(origin: .zero, size: size), styleMask: .borderless,
                backing: .buffered, defer: false)
            window.appearance = NSAppearance(named: look)
            let host = NSHostingView(rootView: view.background(.background))
            window.contentView = host
            host.layoutSubtreeIfNeeded()
            RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.35))
            let image = try #require(host.bitmapImageRepForCachingDisplay(in: host.bounds))
            host.cacheDisplay(in: host.bounds, to: image)
            let png = try #require(image.representation(using: .png, properties: [:]))
            try png.write(to: output.appending(path: "\(name)-\(suffix).png"))
        }
    }

    func drawRecordingWindow(_ name: String, _ screen: Screen) throws {
        let state = RecordingState()
        state.screen = screen
        state.isVisible = true
        state.isSettled = true
        state.hearsNothing = name == "no-sound"
        state.bindings = preferences.choices.bindings
        let margin = RecordingView.margin * 2
        try draw(
            "recording-\(name)",
            size: CGSize(
                width: RecordingView.size.width + margin,
                height: RecordingView.size.height + margin),
            RecordingView(state: state, levels: SoundLevels()) { _ in })
    }
}

@MainActor
@Test(.enabled(if: ProcessInfo.processInfo.environment["GALLERY"] != nil))
func drawEveryScreen() throws {
    let path = try #require(ProcessInfo.processInfo.environment["GALLERY"])
    let output = URL(filePath: path)
    try FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)
    let gallery = try Gallery(output: output)
    let page = CGSize(width: 676, height: 660)

    try gallery.drawRecordingWindow("holding", .holding)
    try gallery.drawRecordingWindow("listening", .listening(trigger: .hold))
    try gallery.drawRecordingWindow("processing", .processing(backup: true))
    try gallery.drawRecordingWindow("no-sound", .listening(trigger: .hold))
    try gallery.drawRecordingWindow("confirming", .confirmingDiscard)
    try gallery.drawRecordingWindow("nothing-heard", .nothingHeard)
    try gallery.drawRecordingWindow("failed", .failed(failure: .timedOut, canRetry: true))
    try gallery.draw(
        "home", size: page,
        Home(library: gallery.library, preferences: gallery.preferences) { _ in })
    try gallery.draw("vocabulary", size: page, VocabularyPane(library: gallery.library))
    try gallery.draw(
        "settings", size: CGSize(width: 676, height: 1_050),
        SettingsPane(
            library: gallery.library, preferences: gallery.preferences,
            updates: UpdateControls(
                version: "2.0.0", problem: nil, installsAutomatically: .constant(false), check: {})
        ) {})
    try gallery.draw(
        "welcome", size: CGSize(width: 860, height: 660),
        Welcome(
            library: gallery.library, preferences: gallery.preferences, access: Access()
        ) {})
    try gallery.draw("icon", size: CGSize(width: 512, height: 512), AppIcon().scaleEffect(0.5))
}
