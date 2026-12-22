import AppKit
import Desktop
import SwiftUI

extension EnvironmentValues {
    @Entry public var hotkeys: HotkeyListener?
}

@MainActor
@Observable
private final class KeyCapture {
    private(set) var isActive = false
    private var monitor: Any?
    private var departure: (any NSObjectProtocol)?
    private var modifier: ModifierKey?
    private var finish: (Shortcut?) -> Void = { _ in }

    func begin(_ finish: @escaping (Shortcut?) -> Void) {
        self.finish = finish
        isActive = true
        departure = NotificationCenter.default.addObserver(
            forName: NSApplication.didResignActiveNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.end() }
        }
        let kinds: NSEvent.EventTypeMask = [
            .keyDown, .flagsChanged, .leftMouseDown, .rightMouseDown,
        ]
        monitor = NSEvent.addLocalMonitorForEvents(matching: kinds) { [weak self] event in
            guard let self else { return event }
            return MainActor.assumeIsolated { self.receive(event) } ? nil : event
        }
    }

    func end(with shortcut: Shortcut? = nil) {
        guard isActive else { return }
        if let monitor { NSEvent.removeMonitor(monitor) }
        if let departure { NotificationCenter.default.removeObserver(departure) }
        monitor = nil
        departure = nil
        modifier = nil
        isActive = false
        finish(shortcut)
    }

    private func receive(_ event: NSEvent) -> Bool {
        switch event.type {
        case .keyDown:
            let flags = event.cgEvent?.flags ?? []
            end(with: .chord(Chord(keyCode: Int64(event.keyCode), flags: flags)))
            return true
        case .flagsChanged:
            let flags = event.cgEvent?.flags ?? []
            let changed = ModifierKey.allCases.first { $0.keyCode == Int64(event.keyCode) }
            if let changed, changed.isDown(in: flags) {
                modifier = changed
            } else if let modifier, modifier == changed {
                end(with: .modifier(modifier))
            }
            return true
        default:
            end()
            return false
        }
    }
}

public struct ShortcutRecorder: View {
    @Binding private var shortcut: Shortcut?
    private let accept: (Shortcut?) -> Bool
    @State private var capture = KeyCapture()
    @Environment(\.hotkeys) private var hotkeys

    public init(_ shortcut: Binding<Shortcut?>, accept: @escaping (Shortcut?) -> Bool) {
        _shortcut = shortcut
        self.accept = accept
    }

    public var body: some View {
        HStack(spacing: 8) {
            Button(action: record) {
                Group {
                    if capture.isActive {
                        Text("Press keys…").foregroundStyle(.tint)
                    } else if let shortcut {
                        Keycaps(shortcut)
                    } else {
                        Text("Set shortcut").foregroundStyle(.secondary)
                    }
                }
                .font(.system(size: 12, weight: .medium))
                .frame(minWidth: 84, minHeight: 28)
                .padding(.horizontal, 6)
                .background(.primary.opacity(0.05), in: .rect(cornerRadius: 8))
                .overlay {
                    RoundedRectangle(cornerRadius: 8)
                        .strokeBorder(
                            capture.isActive ? AnyShapeStyle(.tint) : AnyShapeStyle(.clear))
                }
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            Button("Clear shortcut", systemImage: "xmark.circle.fill") {
                shortcut = nil
                _ = accept(nil)
            }
            .labelStyle(.iconOnly)
            .buttonStyle(.plain)
            .foregroundStyle(.tertiary)
            .opacity(shortcut == nil || capture.isActive ? 0 : 1)
            .disabled(shortcut == nil || capture.isActive)
        }
        .onDisappear { capture.end() }
    }

    private func record() {
        _ = accept(nil)
        listen()
    }

    private func listen() {
        hotkeys?.isPaused = true
        capture.begin { recorded in
            hotkeys?.isPaused = false
            guard let recorded, recorded != shortcut else { return }
            if accept(recorded) { shortcut = recorded } else { listen() }
        }
    }
}
