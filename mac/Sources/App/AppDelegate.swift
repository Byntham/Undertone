import AppKit
import Bridge
import Clock
import Desktop
import Library
import MenuBar
import Preferences
import SwiftUI
import Updates
import Welcome

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate {
    private let navigation = Navigation()
    private let access = Access()
    private let updates = Updates()
    private let recheck = Delay()
    private var coordinator: Coordinator?
    private var testKeys: TestKeys?
    private var window: NSWindow?

    func applicationDidFinishLaunching(_ notification: Notification) {
        do {
            let place = try Place.current()
            Log.open(in: place.logs)
            let isTestCopy = place.surroundings.isTestCopy
            if !isTestCopy { updates.start() }
            let shell = EngineShell { [weak self] in self?.coordinator }
            let engine = try Engine(
                folder: place.data.path(percentEncoded: false), tools: place.surroundings.tools,
                shell: shell)
            let coordinator = Coordinator(
                engine: engine, preferences: Preferences(defaults: place.defaults),
                updates: updates, surroundings: place.surroundings
            ) {
                [weak self] in self?.perform($0)
            }
            self.coordinator = coordinator
            if isTestCopy {
                testKeys = TestKeys { coordinator.hotkeys.press($0) }
            } else {
                watchAccess()
                refreshAccess()
            }
            Task { await coordinator.library.refreshProviders() }
            let library = coordinator.library
            Log.note(
                """
                ready with \(library.dictations.count) dictations \
                and \(library.settings.vocabulary.count) vocabulary entries
                """)
            if isTestCopy { return }
            if !coordinator.preferences.choices.finishedWelcome || !access.accessibility {
                coordinator.preferences.choices.finishedWelcome = false
                openWindow()
            }
        } catch StorageError.AlreadyRunning {
            NSApp.terminate(nil)
        } catch {
            offerWayOut(of: error)
        }
    }

    private func offerWayOut(of error: any Error) {
        Log.note("could not open: \(error.plainReason)")
        let alert = NSAlert()
        alert.messageText = "Undertone can’t open its saved data"
        alert.informativeText =
            "Nothing was deleted. A newer version may fix this.\n\n\(error.plainReason)"
        alert.addButton(withTitle: "Check for Updates")
        alert.addButton(withTitle: "Quit")
        NSApp.setActivationPolicy(.regular)
        NSApp.activate()
        if alert.runModal() == .alertFirstButtonReturn {
            updates.check()
        } else {
            NSApp.terminate(nil)
        }
    }

    func applicationShouldHandleReopen(_ app: NSApplication, hasVisibleWindows: Bool) -> Bool {
        openWindow()
        return true
    }

    func applicationDidBecomeActive(_ notification: Notification) {
        if testKeys == nil { refreshAccess() }
    }

    func applicationWillTerminate(_ notification: Notification) {
        coordinator?.library.finishDeleting()
    }

    func windowWillClose(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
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
