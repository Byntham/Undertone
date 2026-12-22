import AppKit
import Clock
import Design
import SwiftUI

@MainActor
@Observable
private final class ToastState {
    var isVisible = false
}

private struct ToastView: View {
    let state: ToastState

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "doc.on.clipboard").font(.system(size: 18)).foregroundStyle(
                .secondary)
            VStack(alignment: .leading, spacing: 2) {
                Text("Copied to clipboard").font(.system(size: 13, weight: .semibold))
                Text("Nowhere to paste it. Press ⌘V where you want it.")
                    .font(.system(size: 12)).foregroundStyle(.secondary)
            }
        }
        .padding(.horizontal, 16)
        .frame(height: 60)
        .fixedSize()
        .modifier(FloatingCard(cornerRadius: 18))
        .offset(y: state.isVisible ? 0 : -14)
        .blur(radius: state.isVisible ? 0 : 8)
        .opacity(state.isVisible ? 1 : 0)
        .padding(28)
    }
}

@MainActor
public final class Toast {
    private static let size = CGSize(width: 420, height: 116)
    private let state = ToastState()
    private let panel: FloatingPanel
    private let dismissal = Delay()

    public init() {
        panel = FloatingPanel(content: ToastView(state: state), size: Self.size)
        panel.ignoresMouseEvents = true
    }

    public func showCopied() {
        guard let area = NSScreen.main?.visibleFrame else { return }
        panel.setFrameOrigin(
            CGPoint(x: area.midX - Self.size.width / 2, y: area.maxY - Self.size.height + 14))
        panel.orderFrontRegardless()
        withAnimation(.spring(duration: 0.35, bounce: 0.2)) { state.isVisible = true }
        dismissal.run(after: .seconds(4)) { [weak self] in self?.dismiss() }
    }

    private func dismiss() {
        withAnimation(.easeIn(duration: 0.2)) { state.isVisible = false }
        dismissal.run(after: .milliseconds(240)) { [panel] in panel.orderOut(nil) }
    }
}
