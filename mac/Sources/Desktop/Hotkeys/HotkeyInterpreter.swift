import CoreGraphics

public struct HotkeyBindings: Equatable, Sendable {
    public var hold: Shortcut?
    public var toggle: Shortcut?
    public var cancel: Shortcut?

    public init(hold: Shortcut?, toggle: Shortcut?, cancel: Shortcut?) {
        self.hold = hold
        self.toggle = toggle
        self.cancel = cancel
    }
}

public enum HotkeyAction: Equatable, Sendable {
    case holdPressed, holdReleased, holdCombined
    case togglePressed
    case cancelPressed
    case confirmPressed
}

public enum Attention: Sendable {
    case idle, active, confirming
}

public struct HotkeyInterpreter: Sendable {
    public struct Outcome: Equatable, Sendable {
        public var action: HotkeyAction?
        public var swallow: Bool

        static let ignored = Outcome(action: nil, swallow: false)
    }

    private static let returnKeys: Set<Int64> = [36, 76]

    public var bindings: HotkeyBindings
    public var attention = Attention.idle
    private var isHolding = false
    private var toggleModifierArmed = false
    private var swallowedKeys: Set<Int64> = []

    public init(bindings: HotkeyBindings) {
        self.bindings = bindings
    }

    public mutating func handle(_ key: KeyEvent) -> Outcome {
        switch key.kind {
        case .modifiersChanged: modifiersChanged(key)
        case .down: keyDown(key)
        case .up: keyUp(key)
        }
    }

    public mutating func resume(isDown: (Int64) -> Bool) -> HotkeyAction? {
        swallowedKeys = swallowedKeys.filter(isDown)
        toggleModifierArmed = false
        guard isHolding, let hold = bindings.hold, !isDown(hold.keyCode) else { return nil }
        isHolding = false
        return .holdReleased
    }

    public func mouseDown() -> HotkeyAction? {
        guard isHolding, case .modifier = bindings.hold else { return nil }
        return .holdCombined
    }

    private mutating func modifiersChanged(_ key: KeyEvent) -> Outcome {
        if case .modifier(let modifier) = bindings.hold, key.keyCode == modifier.keyCode {
            let isDown = modifier.isDown(in: key.flags)
            guard isDown != isHolding, !isDown || isAlone(modifier, in: key) else {
                return .ignored
            }
            isHolding = isDown
            return Outcome(action: isDown ? .holdPressed : .holdReleased, swallow: false)
        }
        if case .modifier(let modifier) = bindings.toggle, key.keyCode == modifier.keyCode {
            if modifier.isDown(in: key.flags) {
                toggleModifierArmed = isAlone(modifier, in: key)
                return .ignored
            }
            defer { toggleModifierArmed = false }
            return Outcome(action: toggleModifierArmed ? .togglePressed : nil, swallow: false)
        }
        if case .modifier(let modifier) = bindings.cancel, key.keyCode == modifier.keyCode {
            let pressed = modifier.isDown(in: key.flags) && attention != .idle
            return Outcome(action: pressed ? .cancelPressed : nil, swallow: false)
        }
        toggleModifierArmed = false
        return .ignored
    }

    private mutating func keyDown(_ key: KeyEvent) -> Outcome {
        toggleModifierArmed = false
        if swallowedKeys.contains(key.keyCode), key.isRepeat {
            return Outcome(action: nil, swallow: true)
        }
        if let action = chordAction(for: key) {
            swallowedKeys.insert(key.keyCode)
            if action == .holdPressed { isHolding = true }
            return Outcome(action: action, swallow: true)
        }
        if isHolding, case .modifier = bindings.hold {
            return Outcome(action: .holdCombined, swallow: false)
        }
        return .ignored
    }

    private mutating func keyUp(_ key: KeyEvent) -> Outcome {
        guard swallowedKeys.remove(key.keyCode) != nil else { return .ignored }
        if isHolding, case .chord(let chord) = bindings.hold, chord.keyCode == key.keyCode {
            isHolding = false
            return Outcome(action: .holdReleased, swallow: true)
        }
        return Outcome(action: nil, swallow: true)
    }

    private func chordAction(for key: KeyEvent) -> HotkeyAction? {
        if attention == .confirming, Self.returnKeys.contains(key.keyCode) {
            return .confirmPressed
        }
        if attention != .idle, case .chord(let chord) = bindings.cancel,
            chord.matches(key, whileHolding: heldFlags)
        {
            return .cancelPressed
        }
        if case .chord(let chord) = bindings.hold, chord.matches(key) { return .holdPressed }
        if case .chord(let chord) = bindings.toggle, chord.matches(key) { return .togglePressed }
        return nil
    }

    private var heldFlags: CGEventFlags {
        guard isHolding, case .modifier(let modifier) = bindings.hold else { return [] }
        return modifier.chordFlag
    }

    private func isAlone(_ modifier: ModifierKey, in key: KeyEvent) -> Bool {
        ModifierKey.allCases.allSatisfy { $0 == modifier || !$0.isDown(in: key.flags) }
    }
}
