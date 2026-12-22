import Foundation

@MainActor
public final class Delay {
    private var waiting: Task<Void, Never>?

    public init() {}

    public func run(after duration: Duration, _ action: @escaping @MainActor () -> Void) {
        waiting?.cancel()
        waiting = Task {
            do {
                try await Task.sleep(for: duration)
            } catch {
                return
            }
            action()
        }
    }

    public func cancel() {
        waiting?.cancel()
        waiting = nil
    }
}
