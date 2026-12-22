import AppKit
import Bridge
import Clock
import Design
import Preferences
import SwiftUI
import Desktop

@MainActor
public final class MenuBar: NSObject, NSMenuDelegate {
    public enum Command {
        case open, dictate, settings, checkForUpdates, quit
    }

    private enum Light {
        case off, recording, processing, finished, failed

        var color: Color? {
            switch self {
            case .off: nil
            case .recording: .red
            case .processing: .blue
            case .finished: .green
            case .failed: .orange
            }
        }
    }

    private let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    private let preferences: Preferences
    private let updateTitle: () -> String
    private let perform: (Command) -> Void
    private let fading = Delay()

    public init(
        preferences: Preferences, updateTitle: @escaping () -> String,
        perform: @escaping (Command) -> Void
    ) {
        self.updateTitle = updateTitle
        self.preferences = preferences
        self.perform = perform
        super.init()
        let menu = NSMenu()
        menu.delegate = self
        item.menu = menu
        item.button?.setAccessibilityLabel("Undertone")
        light(.off)
    }

    public func show(_ screen: Screen) {
        fading.cancel()
        switch screen {
        case .holding, .listening, .confirmingDiscard: light(.recording)
        case .processing: light(.processing)
        case .failed: light(.failed)
        case .nothingHeard, .hidden: light(.off)
        }
    }

    public func showFinished() {
        light(.finished)
        fading.run(after: .seconds(3)) { [weak self] in self?.light(.off) }
    }

    private func light(_ light: Light) {
        let glyph = HStack(spacing: 4) {
            Logo().fill(.black).frame(width: 15, height: 15)
            if let color = light.color { Circle().fill(color).frame(width: 6, height: 6) }
        }
        let renderer = ImageRenderer(content: glyph.frame(height: 18))
        renderer.scale = 2
        guard let image = renderer.nsImage else { return }
        if light.color == nil {
            image.isTemplate = true
            item.button?.image = image
        } else {
            item.button?.image = tinted(light)
        }
    }

    private func tinted(_ light: Light) -> NSImage {
        let color = NSColor(light.color ?? .clear)
        return NSImage(size: CGSize(width: 25, height: 18), flipped: true) { _ in
            NSColor.labelColor.setFill()
            let logo = Logo().path(in: CGRect(x: 0, y: 1.5, width: 15, height: 15))
            NSBezierPath(cgPath: logo.cgPath).fill()
            color.setFill()
            NSBezierPath(ovalIn: CGRect(x: 19, y: 6, width: 6, height: 6)).fill()
            return true
        }
    }

    public func menuNeedsUpdate(_ menu: NSMenu) {
        menu.items = [
            entry("Open Undertone", #selector(open), key: "o"),
            dictation(),
            .separator(),
            microphones(),
            entry("Settings…", #selector(settings), key: ","),
            entry(updateTitle(), #selector(checkForUpdates)),
            .separator(),
            entry("Quit Undertone", #selector(quit), key: "q"),
        ]
    }

    private func dictation() -> NSMenuItem {
        let entry = entry("Start or Stop Dictation", #selector(dictate))
        let shortcut = preferences.choices.toggle ?? preferences.choices.hold
        entry.badge = shortcut.map { NSMenuItemBadge(string: $0.keycaps.joined(separator: " ")) }
        return entry
    }

    private func microphones() -> NSMenuItem {
        let parent = NSMenuItem(title: "Microphone", action: nil, keyEquivalent: "")
        let menu = NSMenu()
        let automatic = InputDevice.systemDefault().map { "System Default (\($0.name))" }
        menu.addItem(microphone(automatic ?? "System Default", id: nil))
        menu.addItem(.separator())
        for device in InputDevice.all() { menu.addItem(microphone(device.name, id: device.id)) }
        parent.submenu = menu
        return parent
    }

    private func microphone(_ title: String, id: String?) -> NSMenuItem {
        let choice = entry(title, #selector(chooseMicrophone))
        choice.representedObject = id
        choice.state = preferences.choices.microphoneID == id ? .on : .off
        return choice
    }

    private func entry(_ title: String, _ action: Selector, key: String = "") -> NSMenuItem {
        let entry = NSMenuItem(title: title, action: action, keyEquivalent: key)
        entry.target = self
        return entry
    }

    @objc private func open() { perform(.open) }
    @objc private func dictate() { perform(.dictate) }
    @objc private func settings() { perform(.settings) }
    @objc private func checkForUpdates() { perform(.checkForUpdates) }
    @objc private func quit() { perform(.quit) }
    @objc private func chooseMicrophone(_ sender: NSMenuItem) {
        preferences.choices.microphoneID = sender.representedObject as? String
    }
}
