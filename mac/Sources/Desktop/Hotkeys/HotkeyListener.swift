import CoreGraphics
import Foundation

@MainActor
public final class HotkeyListener {
    public var onAction: (HotkeyAction) -> Void = { _ in }
    public var isPaused = false
    private var interpreter: HotkeyInterpreter
    private var tap: CFMachPort?

    public init(bindings: HotkeyBindings) {
        interpreter = HotkeyInterpreter(bindings: bindings)
    }

    public func use(_ bindings: HotkeyBindings) {
        guard bindings != interpreter.bindings else { return }
        let attention = interpreter.attention
        interpreter = HotkeyInterpreter(bindings: bindings)
        interpreter.attention = attention
    }

    public func pay(_ attention: Attention) {
        interpreter.attention = attention
    }

    @discardableResult
    public func start() -> Bool {
        if let tap, CGEvent.tapIsEnabled(tap: tap) { return true }
        if let tap { CFMachPortInvalidate(tap) }
        tap = nil
        let kinds: [CGEventType] = [
            .keyDown, .keyUp, .flagsChanged, .leftMouseDown, .rightMouseDown, .otherMouseDown,
        ]
        let mask = kinds.reduce(CGEventMask(0)) { $0 | (1 << $1.rawValue) }
        let created = CGEvent.tapCreate(
            tap: .cgSessionEventTap,
            place: .headInsertEventTap,
            options: .defaultTap,
            eventsOfInterest: mask,
            callback: { _, type, event, context in
                guard let context else { return Unmanaged.passUnretained(event) }
                let listener = Unmanaged<HotkeyListener>.fromOpaque(context).takeUnretainedValue()
                let swallow = MainActor.assumeIsolated { listener.receive(type, event) }
                return swallow ? nil : Unmanaged.passUnretained(event)
            },
            userInfo: Unmanaged.passUnretained(self).toOpaque()
        )
        guard let created else { return false }
        tap = created
        CFRunLoopAddSource(
            CFRunLoopGetMain(), CFMachPortCreateRunLoopSource(nil, created, 0), .commonModes)
        return true
    }

    private func receive(_ type: CGEventType, _ event: CGEvent) -> Bool {
        let kind: KeyEvent.Kind
        switch type {
        case .keyDown: kind = .down
        case .keyUp: kind = .up
        case .flagsChanged: kind = .modifiersChanged
        case .leftMouseDown, .rightMouseDown, .otherMouseDown:
            if !isPaused, let action = interpreter.mouseDown() { onAction(action) }
            return false
        case .tapDisabledByTimeout, .tapDisabledByUserInput:
            if let tap { CGEvent.tapEnable(tap: tap, enable: true) }
            let missed = interpreter.resume { key in
                CGEventSource.keyState(.combinedSessionState, key: CGKeyCode(key))
            }
            if let missed { onAction(missed) }
            return false
        default: return false
        }
        guard !isPaused, event.getIntegerValueField(.eventSourceUserData) != FrontmostApp.eventMark
        else {
            return false
        }
        return press(
            KeyEvent(
                kind: kind,
                keyCode: event.getIntegerValueField(.keyboardEventKeycode),
                flags: event.flags,
                isRepeat: event.getIntegerValueField(.keyboardEventAutorepeat) != 0
            ))
    }

    @discardableResult
    public func press(_ key: KeyEvent) -> Bool {
        let outcome = interpreter.handle(key)
        if let action = outcome.action { onAction(action) }
        return outcome.swallow
    }
}
