import AppKit
import SwiftUI

public struct Glass: NSViewRepresentable {
    private let cornerRadius: CGFloat

    public init(cornerRadius: CGFloat) {
        self.cornerRadius = cornerRadius
    }

    public func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.material = .hudWindow
        view.blendingMode = .behindWindow
        view.state = .active
        view.wantsLayer = true
        view.layer?.cornerRadius = cornerRadius
        view.layer?.cornerCurve = .continuous
        view.layer?.masksToBounds = true
        return view
    }

    public func updateNSView(_ view: NSVisualEffectView, context: Context) {}
}

public struct FloatingCard: ViewModifier {
    private let cornerRadius: CGFloat
    @Environment(\.colorScheme) private var scheme

    public init(cornerRadius: CGFloat) {
        self.cornerRadius = cornerRadius
    }

    public func body(content: Content) -> some View {
        content
            .background {
                ZStack {
                    Glass(cornerRadius: cornerRadius)
                    shape.fill(scheme == .dark ? .black.opacity(0.42) : .white.opacity(0.5))
                }
            }
            .overlay { shape.strokeBorder(.white.opacity(scheme == .dark ? 0.13 : 0.6)) }
            .overlay { shape.inset(by: -0.5).stroke(.black.opacity(scheme == .dark ? 0.55 : 0.14)) }
            .shadow(color: .black.opacity(scheme == .dark ? 0.34 : 0.18), radius: 16, y: 8)
    }

    private var shape: RoundedRectangle {
        RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
    }
}

public final class FloatingPanel: NSPanel {
    public init(content: some View, size: CGSize) {
        super.init(
            contentRect: CGRect(origin: .zero, size: size),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        contentView = DraggableHost(rootView: content)
        level = .statusBar
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        backgroundColor = .clear
        isOpaque = false
        hasShadow = false
        hidesOnDeactivate = false
        isReleasedWhenClosed = false
        animationBehavior = .none
    }

    public override var canBecomeKey: Bool { false }
}

private final class DraggableHost<Content: View>: NSHostingView<Content> {
    override var mouseDownCanMoveWindow: Bool { true }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}
