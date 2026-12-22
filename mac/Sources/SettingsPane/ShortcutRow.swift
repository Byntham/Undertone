import Design
import Desktop
import SwiftUI

struct ShortcutRow: View {
    let title: String
    let detail: String
    @Binding var shortcut: Shortcut?
    let owner: (Shortcut) -> String?
    @State private var refusal: String?

    var body: some View {
        Row(title, detail: refusal ?? detail, isWarning: refusal != nil) {
            ShortcutRecorder($shortcut) { recorded in
                refusal = recorded.flatMap(reasonToRefuse)
                return refusal == nil
            }
        }
    }

    private func reasonToRefuse(_ recorded: Shortcut) -> String? {
        if let owner = owner(recorded) { return "Already used for \(owner)." }
        if recorded.isTypedText { return "Add ⌘, ⌥ or ⌃, or you couldn’t type that key." }
        return nil
    }
}
