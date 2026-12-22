import CoreGraphics
import Desktop

enum KeyNames {
    private static let special: [Int64: String] = [
        36: "Return", 48: "Tab", 49: "Space", 51: "Delete", 53: "esc", 76: "Enter",
        115: "Home", 116: "Page Up", 117: "Forward Delete", 119: "End", 121: "Page Down",
        123: "←", 124: "→", 125: "↓", 126: "↑",
        122: "F1", 120: "F2", 99: "F3", 118: "F4", 96: "F5", 97: "F6", 98: "F7", 100: "F8",
        101: "F9", 109: "F10", 103: "F11", 111: "F12", 105: "F13", 107: "F14", 113: "F15",
        106: "F16", 64: "F17", 79: "F18", 80: "F19", 90: "F20",
    ]

    static func name(of keyCode: Int64) -> String {
        special[keyCode] ?? KeyboardLayout.character(for: keyCode)?.uppercased() ?? "Key \(keyCode)"
    }
}

extension ModifierKey {
    public var label: String {
        switch self {
        case .leftCommand: "Left ⌘"
        case .rightCommand: "Right ⌘"
        case .leftOption: "Left ⌥"
        case .rightOption: "Right ⌥"
        case .leftControl: "Left ⌃"
        case .rightControl: "Right ⌃"
        case .leftShift: "Left ⇧"
        case .rightShift: "Right ⇧"
        case .function: "fn"
        }
    }
}

extension Shortcut {
    @MainActor
    public var keycaps: [String] {
        switch self {
        case .modifier(let key): return [key.label]
        case .chord(let chord):
            let symbols: [(CGEventFlags, String)] = [
                (.maskControl, "⌃"), (.maskAlternate, "⌥"), (.maskShift, "⇧"), (.maskCommand, "⌘"),
            ]
            return symbols.filter { chord.flags.contains($0.0) }.map(\.1)
                + [KeyNames.name(of: chord.keyCode)]
        }
    }
}
