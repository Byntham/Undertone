import Bridge
import Foundation

@MainActor
protocol EffectHandler: AnyObject {
    func startRecorder(take: UInt64, path: String)
    func finishRecorder()
    func discardRecorder()
    func paste(take: UInt64, text: String)
    func show(_ screen: Screen)
    func play(_ cue: Cue)
    func historyChanged()
}

final class EngineShell: Shell, Sendable {
    private let handler: @MainActor @Sendable () -> EffectHandler?

    init(handler: @escaping @MainActor @Sendable () -> EffectHandler?) {
        self.handler = handler
    }

    func startRecorder(take: UInt64, path: String) {
        inOrder { $0.startRecorder(take: take, path: path) }
    }

    func finishRecorder(take: UInt64) { inOrder { $0.finishRecorder() } }
    func discardRecorder(take: UInt64) { inOrder { $0.discardRecorder() } }
    func paste(take: UInt64, text: String) { inOrder { $0.paste(take: take, text: text) } }
    func show(screen: Screen) { inOrder { $0.show(screen) } }
    func play(cue: Cue) { inOrder { $0.play(cue) } }
    func historyChanged() { inOrder { $0.historyChanged() } }

    private func inOrder(_ work: @escaping @MainActor @Sendable (EffectHandler) -> Void) {
        DispatchQueue.main.async { [handler] in
            MainActor.assumeIsolated {
                if let handler = handler() { work(handler) }
            }
        }
    }
}
