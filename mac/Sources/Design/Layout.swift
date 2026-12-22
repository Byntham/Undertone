import SwiftUI

public struct Pane<Content: View>: View {
    private let title: String
    private let content: Content

    public init(_ title: String, @ViewBuilder content: () -> Content) {
        self.title = title
        self.content = content()
    }

    public var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                Text(title).font(.system(size: 22, weight: .bold))
                content
            }
            .frame(maxWidth: 620, alignment: .leading)
            .padding(.horizontal, 32)
            .padding(.top, 30)
            .padding(.bottom, 32)
            .frame(maxWidth: .infinity)
        }
    }
}

public struct Card<Content: View>: View {
    private let title: String?
    private let content: Content

    public init(_ title: String? = nil, @ViewBuilder content: () -> Content) {
        self.title = title
        self.content = content()
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let title {
                Text(title).font(.system(size: 13, weight: .semibold)).foregroundStyle(.secondary)
                    .padding(.leading, 4)
            }
            VStack(spacing: 0) {
                Group(subviews: content) { rows in
                    ForEach(rows) { row in
                        row.padding(.horizontal, 16).padding(.vertical, 12)
                        if row.id != rows.last?.id { Divider().padding(.leading, 16) }
                    }
                }
            }
            .background(.primary.opacity(0.045), in: .rect(cornerRadius: 14))
            .overlay { RoundedRectangle(cornerRadius: 14).strokeBorder(.primary.opacity(0.07)) }
        }
    }
}

public struct Row<Control: View>: View {
    private let title: String
    private let detail: String?
    private let isWarning: Bool
    private let control: Control

    public init(
        _ title: String, detail: String? = nil, isWarning: Bool = false,
        @ViewBuilder control: () -> Control
    ) {
        self.title = title
        self.detail = detail
        self.isWarning = isWarning
        self.control = control()
    }

    public var body: some View {
        HStack(spacing: 16) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.system(size: 13, weight: .medium))
                if let detail {
                    Text(detail).font(.system(size: 12))
                        .foregroundStyle(
                            isWarning ? AnyShapeStyle(.orange) : AnyShapeStyle(.secondary)
                        )
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: 8)
            control
        }
        .frame(minHeight: 28)
    }
}
