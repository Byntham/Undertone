import AppKit

public final class Page: Destination {
    public let pasteboard = NSPasteboard(name: NSPasteboard.Name("com.byntham.undertone.test"))
    private let file: URL

    public init(file: URL) {
        self.file = file
    }

    public func focus() -> Focus? {
        guard let text else { return Focus(app: "Page", place: .nowhere) }
        return Focus(
            app: "Page",
            place: .text(before: text.last, after: nil) { [weak self] in
                self?.text.map { FieldContents(length: $0.count, caret: $0.count, selected: 0) }
            })
    }

    public func pressPaste() {
        guard let text, let pasted = pasteboard.string(forType: .string) else { return }
        do {
            try (text + pasted).write(to: file, atomically: true, encoding: .utf8)
        } catch {
            Log.note("the page could not be written: \(error.localizedDescription)")
        }
    }

    private var text: String? { try? String(contentsOf: file, encoding: .utf8) }
}
