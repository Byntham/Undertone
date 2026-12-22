import SwiftUI

public struct StatusBadge: View {
    public enum Status: Equatable {
        case checking
        case good(String)
        case bad(String)
    }

    private let status: Status

    public init(_ status: Status) {
        self.status = status
    }

    public var body: some View {
        switch status {
        case .checking:
            ProgressView().controlSize(.small)
        case .good(let text):
            Label(text, systemImage: "checkmark.circle.fill").foregroundStyle(.green)
                .font(.system(size: 12, weight: .medium))
        case .bad(let text):
            Label(text, systemImage: "exclamationmark.circle.fill").foregroundStyle(.orange)
                .font(.system(size: 12, weight: .medium))
        }
    }
}
