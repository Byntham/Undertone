import AppKit
import Bridge
import Clock
import Desktop
import MenuBar
import Preferences
import SwiftUI
import Welcome

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate {
    private let navigation = Navigation()
    private let access = Access()
    private let recheck = Delay()
    private var coordinator: Coordinator?
    private var window: NSWindow?

    func applicationDidFinishLaunching(_ notification: Notification) {
        Log.open()
        do {
            let folder = try Self.folder()
            let shell = EngineShell { [weak self] in self?.coordinator }
            let engine = try Engine(folder: folder.path(percentEncoded: false), shell: shell)
            let coordinator = Coordinator(engine: engine, preferences: Preferences()) {
                [weak self] in self?.perform($0)
            }
            self.coordinator = coordinator
            coordinator.hotkeys.start()
            coordinator.updates.start()
            watchAccess()
            refreshAccess()
            Task { await coordinator.library.refreshProviders() }
            if !coordinator.preferences.choices.finishedWelcome || !access.accessibility {
                coordinator.preferences.choices.finishedWelcome = false
                openWindow()
            }
        } catch {
            NSAlert(error: error).runModal()
            NSApp.terminate(nil)
        }
    }

    func applicationShouldHandleReopen(_ app: NSApplication, hasVisibleWindows: Bool) -> Bool {
        openWindow()
        return true
    }

    func applicationDidBecomeActive(_ notification: Notification) { refreshAccess() }

    func applicationWillTerminate(_ notification: Notification) {
        coordinator?.library.finishDeleting()
    }

    func windowWillClose(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
    }

    private static func folder() throws -> URL {
        if let chosen = ProcessInfo.processInfo.environment["UNDERTONE_FOLDER"] {
            return URL(filePath: chosen)
        }
        return try FileManager.default.url(
            for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil,
            create: true
        ).appending(path: "Undertone")
    }

    private func watchAccess() {
        DistributedNotificationCenter.default().addObserver(
            forName: Notification.Name("com.apple.accessibility.api"), object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.recheck.run(after: .milliseconds(400)) { self?.refreshAccess() }
            }
        }
    }

    private func refreshAccess() {
        access.refresh()
        Log.note("microphone \(access.microphone), accessibility \(access.accessibility)")
        if access.accessibility { coordinator?.hotkeys.start() }
    }

    private func perform(_ command: MenuBar.Command) {
        switch command {
        case .open:
            navigation.section = .home
            openWindow()
        case .settings:
            navigation.section = .settings
            openWindow()
        case .dictate: coordinator?.engine.send(input: .togglePressed)
        case .checkForUpdates: coordinator?.updates.check()
        case .quit: NSApp.terminate(nil)
        }
    }

    private func openWindow() {
        guard let coordinator else { return }
        let window = window ?? makeWindow(coordinator)
        self.window = window
        NSApp.setActivationPolicy(.regular)
        window.makeKeyAndOrderFront(nil)
        NSApp.activate()
    }

    private func makeWindow(_ coordinator: Coordinator) -> NSWindow {
        let window = NSWindow(
            contentRect: CGRect(x: 0, y: 0, width: 860, height: 660),
            styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
            backing: .buffered, defer: false)
        window.title = "Undertone"
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        window.isReleasedWhenClosed = false
        window.contentMinSize = CGSize(width: 760, height: 520)
        window.delegate = self
        window.contentView = NSHostingView(
            rootView: MainView(coordinator: coordinator, navigation: navigation, access: access) {
                coordinator.preferences.choices.finishedWelcome = true
            })
        window.center()
        window.setFrameAutosaveName("Main")
        return window
    }
}
