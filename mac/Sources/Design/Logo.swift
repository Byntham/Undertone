import SwiftUI

public struct Logo: Shape {
    private static let heights: [CGFloat] = [0.34, 0.72, 1, 0.72, 0.34]

    public init() {}

    public func path(in rect: CGRect) -> Path {
        let side = min(rect.width, rect.height)
        let origin = CGPoint(x: rect.midX - side / 2, y: rect.midY - side / 2)
        let count = CGFloat(Self.heights.count)
        let width = side * 0.115
        let gap = (side - width * count) / (count - 1)
        return Path { path in
            for (index, height) in Self.heights.enumerated() {
                let bar = CGRect(
                    x: origin.x + CGFloat(index) * (width + gap),
                    y: origin.y + side * (1 - height) / 2,
                    width: width,
                    height: side * height
                )
                path.addRoundedRect(
                    in: bar, cornerSize: CGSize(width: width / 2, height: width / 2))
            }
        }
    }
}

public struct AppIcon: View {
    public init() {}

    public var body: some View {
        RoundedRectangle(cornerRadius: 185, style: .continuous)
            .fill(
                LinearGradient(
                    colors: [Color(white: 0.27), Color(white: 0.09)],
                    startPoint: .top, endPoint: .bottom)
            )
            .overlay {
                RoundedRectangle(cornerRadius: 185, style: .continuous)
                    .strokeBorder(.white.opacity(0.14), lineWidth: 5)
            }
            .overlay { Logo().fill(.white).frame(width: 400, height: 400) }
            .frame(width: 824, height: 824)
            .shadow(color: .black.opacity(0.35), radius: 18, y: 12)
            .frame(width: 1_024, height: 1_024)
    }
}
