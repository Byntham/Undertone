import AppKit
import Clock
import Design
import SwiftUI

@MainActor
@Observable
private final class ToastState {
    var message = Toast.Message.copied
    var isVisible = false
}

private struct ToastView: View {
    let state: ToastState

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: state.message.symbol).font(.system(size: 18)).foregroundStyle(
                .secondary)
            VStack(alignment: .leading, spacing: 2) {
                Text(state.message.title).font(.system(size: 13, weight: .semibold))
                Text(state.message.detail)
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
    public enum Message {
        case copied, partlySaved

        var symbol: String {
            switch self {
            case .copied: "doc.on.clipboard"
            case .partlySaved: "externaldrive.badge.exclamationmark"
            }
        }

        var title: String {
            switch self {
            case .copied: "Copied to clipboard"
            case .partlySaved: "Part of that recording was lost"
            }
        }

        var detail: String {
            switch self {
            case .copied: "Nowhere to paste it. Press ⌘V where you want it."
            case .partlySaved: "This Mac couldn’t save it. Is the disk full?"
            }
        }
    }

    private static let size = CGSize(width: 420, height: 116)
    private let state = ToastState()
    private let panel: FloatingPanel
    private let dismissal = Delay()

    public init() {
        panel = FloatingPanel(content: ToastView(state: state), size: Self.size)
        panel.ignoresMouseEvents = true
    }

    public func show(_ message: Message) {
        state.message = message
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
