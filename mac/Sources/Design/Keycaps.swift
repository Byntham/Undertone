import SwiftUI
import Desktop

public struct Keycaps: View {
    public enum Size {
        case small, regular
    }

    private let shortcut: Shortcut
    private let size: Size

    public init(_ shortcut: Shortcut, size: Size = .regular) {
        self.shortcut = shortcut
        self.size = size
    }

    public var body: some View {
        HStack(spacing: 3) {
            ForEach(Array(shortcut.keycaps.enumerated()), id: \.offset) { _, name in
                Text(name)
                    .font(.system(size: size == .small ? 11 : 12, weight: .semibold))
                    .padding(.horizontal, size == .small ? 5 : 7)
                    .frame(minWidth: height, minHeight: height)
                    .background(.primary.opacity(0.13), in: .rect(cornerRadius: 5))
            }
        }
        .fixedSize()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(shortcut.keycaps.joined(separator: " "))
    }

    private var height: CGFloat { size == .small ? 18 : 23 }
}
