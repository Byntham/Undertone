import CoreGraphics
import Testing

@testable import Desktop

private let space: Int64 = 49
private let escape: Int64 = 53
private let letterC: Int64 = 8
private let rightCommandDown = CGEventFlags(rawValue: CGEventFlags.maskCommand.rawValue | 0x10)

private func interpreter() -> HotkeyInterpreter {
    HotkeyInterpreter(
        bindings: HotkeyBindings(
            hold: .modifier(.rightCommand),
            toggle: .chord(Chord(keyCode: space, flags: .maskAlternate)),
            cancel: .chord(Chord(keyCode: escape, flags: []))
        ))
}

private func rightCommand(isDown: Bool) -> KeyEvent {
    KeyEvent(kind: .modifiersChanged, keyCode: 54, flags: isDown ? rightCommandDown : [])
}

@Test func holdingAModifierPressesAndReleases() {
    var keys = interpreter()
    #expect(keys.handle(rightCommand(isDown: true)).action == .holdPressed)
    #expect(keys.handle(rightCommand(isDown: false)).action == .holdReleased)
}

@Test func usingTheHeldModifierInAShortcutLetsItThrough() {
    var keys = interpreter()
    _ = keys.handle(rightCommand(isDown: true))
    let outcome = keys.handle(KeyEvent(kind: .down, keyCode: letterC, flags: rightCommandDown))
    #expect(outcome == .init(action: .holdCombined, swallow: false))
}

@Test func theToggleChordIsSwallowedOnceIncludingRepeats() {
    var keys = interpreter()
    let down = KeyEvent(kind: .down, keyCode: space, flags: .maskAlternate)
    let again = KeyEvent(kind: .down, keyCode: space, flags: .maskAlternate, isRepeat: true)
    let up = KeyEvent(kind: .up, keyCode: space, flags: .maskAlternate)
    #expect(keys.handle(down) == .init(action: .togglePressed, swallow: true))
    #expect(keys.handle(again) == .init(action: nil, swallow: true))
    #expect(keys.handle(up) == .init(action: nil, swallow: true))
    #expect(keys.handle(KeyEvent(kind: .down, keyCode: space, flags: [])) == .ignored)
}

@Test func escapeAndReturnBelongToOtherAppsUntilNeeded() {
    var keys = interpreter()
    let escapeDown = KeyEvent(kind: .down, keyCode: escape, flags: [])
    let returnDown = KeyEvent(kind: .down, keyCode: 36, flags: [])
    #expect(keys.handle(escapeDown) == .ignored)
    keys.attention = .active
    #expect(keys.handle(escapeDown).action == .cancelPressed)
    #expect(keys.handle(returnDown) == .ignored)
    keys.attention = .confirming
    #expect(keys.handle(returnDown).action == .confirmPressed)
}

@Test func clickingWithTheHeldModifierIsAShortcutToo() {
    var keys = interpreter()
    #expect(keys.mouseDown() == nil)
    _ = keys.handle(rightCommand(isDown: true))
    #expect(keys.mouseDown() == .holdCombined)
}

@Test func shortcutsThatWouldEatTypingAreRecognised() {
    #expect(Shortcut.chord(Chord(keyCode: 0, flags: [])).isTypedText)
    #expect(Shortcut.chord(Chord(keyCode: 0, flags: .maskShift)).isTypedText)
    #expect(!Shortcut.chord(Chord(keyCode: 0, flags: .maskControl)).isTypedText)
    #expect(!Shortcut.chord(Chord(keyCode: escape, flags: [])).isTypedText)
    #expect(!Shortcut.modifier(.rightCommand).isTypedText)
}

@Test func escapeCancelsEvenThoughTheHeldKeyAddsItsFlag() {
    var keys = interpreter()
    _ = keys.handle(rightCommand(isDown: true))
    keys.attention = .active
    let escapeDown = KeyEvent(kind: .down, keyCode: escape, flags: rightCommandDown)
    #expect(keys.handle(escapeDown) == .init(action: .cancelPressed, swallow: true))
}

@Test func aReleaseMissedWhileListeningWasInterruptedStillEndsTheHold() {
    var keys = interpreter()
    _ = keys.handle(rightCommand(isDown: true))
    #expect(keys.resume { _ in true } == nil)
    #expect(keys.resume { _ in false } == .holdReleased)
    #expect(keys.resume { _ in false } == nil)
}
