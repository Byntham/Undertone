import Clock
import CoreGraphics
import Desktop
import Foundation

@MainActor
final class TestKeys {
    static let request = Notification.Name("com.byntham.undertone.test.keys")
    private let press: (KeyEvent) -> Void
    private let steps: AsyncStream<String>.Continuation
    private var held: CGEventFlags = []

    init(press: @escaping (KeyEvent) -> Void) {
        self.press = press
        let (stream, steps) = AsyncStream.makeStream(of: String.self)
        self.steps = steps
        Task { [weak self] in
            for await step in stream { await self?.take(step) }
        }
        DistributedNotificationCenter.default().addObserver(
            forName: Self.request, object: nil, queue: .main
        ) { notice in
            for step in (notice.object as? String ?? "").split(separator: " ") {
                steps.yield(String(step))
            }
        }
    }

    private func take(_ step: String) async {
        if let milliseconds = Int(step) {
            await pause(for: .milliseconds(milliseconds))
            return
        }
        switch step {
        case "hold": change(.rightCommand, isDown: true)
        case "release": change(.rightCommand, isDown: false)
        case "toggle": tap(49, .maskAlternate)
        case "esc": tap(53, held)
        case "return": tap(36, held)
        case "c": tap(8, held)
        default: Log.note("unknown key: \(step)")
        }
        Log.note("key \(step)")
    }

    private func change(_ key: ModifierKey, isDown: Bool) {
        held = isDown ? CGEventFlags(rawValue: CGEventFlags.maskCommand.rawValue | 0x10) : []
        press(KeyEvent(kind: .modifiersChanged, keyCode: key.keyCode, flags: held, isRepeat: false))
    }

    private func tap(_ keyCode: Int64, _ flags: CGEventFlags) {
        for kind in [KeyEvent.Kind.down, .up] {
            press(KeyEvent(kind: kind, keyCode: keyCode, flags: flags, isRepeat: false))
        }
    }
}
