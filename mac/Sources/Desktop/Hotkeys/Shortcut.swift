import CoreGraphics

public enum ModifierKey: String, Codable, CaseIterable, Sendable {
    case leftCommand, rightCommand
    case leftOption, rightOption
    case leftControl, rightControl
    case leftShift, rightShift
    case function

    public var keyCode: Int64 {
        switch self {
        case .leftCommand: 55
        case .rightCommand: 54
        case .leftOption: 58
        case .rightOption: 61
        case .leftControl: 59
        case .rightControl: 62
        case .leftShift: 56
        case .rightShift: 60
        case .function: 63
        }
    }

    var chordFlag: CGEventFlags {
        switch self {
        case .leftCommand, .rightCommand: .maskCommand
        case .leftOption, .rightOption: .maskAlternate
        case .leftControl, .rightControl: .maskControl
        case .leftShift, .rightShift: .maskShift
        case .function: []
        }
    }

    var deviceFlag: UInt64 {
        switch self {
        case .leftControl: 0x1
        case .leftShift: 0x2
        case .rightShift: 0x4
        case .leftCommand: 0x8
        case .rightCommand: 0x10
        case .leftOption: 0x20
        case .rightOption: 0x40
        case .rightControl: 0x2000
        case .function: CGEventFlags.maskSecondaryFn.rawValue
        }
    }

    public func isDown(in flags: CGEventFlags) -> Bool {
        flags.rawValue & deviceFlag != 0
    }
}

public struct Chord: Codable, Hashable, Sendable {
    public static let modifierMask: CGEventFlags = [
        .maskCommand, .maskAlternate, .maskControl, .maskShift,
    ]

    public let keyCode: Int64
    public let modifiers: UInt64

    public init(keyCode: Int64, flags: CGEventFlags) {
        self.keyCode = keyCode
        self.modifiers = flags.intersection(Self.modifierMask).rawValue
    }

    public var flags: CGEventFlags { CGEventFlags(rawValue: modifiers) }

    func matches(_ key: KeyEvent, whileHolding held: CGEventFlags = []) -> Bool {
        let pressed = key.flags.intersection(Self.modifierMask)
        return key.keyCode == keyCode
            && (pressed == flags || pressed.subtracting(held) == flags)
    }
}

public enum Shortcut: Codable, Hashable, Sendable {
    private static let keysThatTypeNothing: Set<Int64> = [
        53, 122, 120, 99, 118, 96, 97, 98, 100, 101, 109, 103, 111, 105, 107, 113, 106, 64, 79, 80,
        90,
    ]

    case modifier(ModifierKey)
    case chord(Chord)

    var keyCode: Int64 {
        switch self {
        case .modifier(let key): key.keyCode
        case .chord(let chord): chord.keyCode
        }
    }

    public var isTypedText: Bool {
        guard case .chord(let chord) = self else { return false }
        return chord.flags.isDisjoint(with: [.maskCommand, .maskAlternate, .maskControl])
            && !Self.keysThatTypeNothing.contains(chord.keyCode)
    }
}

public struct KeyEvent: Sendable {
    public enum Kind: Sendable {
        case down, up, modifiersChanged
    }

    public let kind: Kind
    public let keyCode: Int64
    public let flags: CGEventFlags
    public let isRepeat: Bool

    public init(kind: Kind, keyCode: Int64, flags: CGEventFlags, isRepeat: Bool = false) {
        self.kind = kind
        self.keyCode = keyCode
        self.flags = flags
        self.isRepeat = isRepeat
    }
}
