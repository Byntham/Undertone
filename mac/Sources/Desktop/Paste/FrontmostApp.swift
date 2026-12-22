import AppKit
import ApplicationServices

public final class FrontmostApp: Destination {
    nonisolated static let eventMark: Int64 = 0x55_4E_44_52
    private static let vOnQwerty: Int64 = 9
    public let pasteboard = NSPasteboard.general

    public init() {}

    public func focus() -> Focus? {
        guard let app = NSWorkspace.shared.frontmostApplication else { return nil }
        return Focus(app: app.localizedName ?? "", place: FocusedField.place(in: app))
    }

    public func pressPaste() {
        let source = CGEventSource(stateID: .privateState)
        let vKey = CGKeyCode(KeyboardLayout.keyCode(for: "v") ?? Self.vOnQwerty)
        for isDown in [true, false] {
            let event = CGEvent(keyboardEventSource: source, virtualKey: vKey, keyDown: isDown)
            event?.flags = .maskCommand
            event?.setIntegerValueField(.eventSourceUserData, value: Self.eventMark)
            event?.post(tap: .cgSessionEventTap)
        }
    }
}
