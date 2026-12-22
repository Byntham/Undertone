import AppKit
import Clock

@MainActor
public final class Paster {
    public enum Outcome: Equatable {
        case pasted(app: String)
        case copied
    }

    nonisolated static let eventMark: Int64 = 0x55_4E_44_52
    private static let vOnQwerty: Int64 = 9
    private static let timeToRead = Duration.milliseconds(600)
    private static let timeToReadUnseen = Duration.milliseconds(1_200)
    private static let transient = NSPasteboard.PasteboardType("org.nspasteboard.TransientType")

    public var onUndelivered: () -> Void = {}
    public var onIdle: () -> Void = {}
    public var isBusy: Bool { isDelivering || !waiting.isEmpty }
    private let pasteboard = NSPasteboard.general
    private let reading = Delay()
    private var waiting: [(text: String, report: (Outcome) -> Void)] = []
    private var isDelivering = false

    public init() {}

    public func paste(_ text: String, then report: @escaping (Outcome) -> Void) {
        waiting.append((text, report))
        pasteNext()
    }

    public func copy(_ text: String) {
        pasteboard.prepareForNewContents(with: .currentHostOnly)
        pasteboard.setString(text, forType: .string)
    }

    private func pasteNext() {
        guard !isDelivering, !waiting.isEmpty else { return }
        let (text, report) = waiting.removeFirst()
        guard let app = NSWorkspace.shared.frontmostApplication else {
            copy(text)
            report(.copied)
            return pasteNext()
        }
        switch FocusedField.target(in: app) {
        case .nowhere:
            copy(text)
            report(.copied)
            return pasteNext()
        case .text(let field, let spaceBefore, let spaceAfter):
            let spaced = (spaceBefore ? " " : "") + text + (spaceAfter ? " " : "")
            if let before = FocusedField.contents(of: field) {
                insert(spaced) {
                    FocusedField.contents(of: field).map { $0 != before } ?? false
                }
            } else {
                insert(spaced, waiting: Self.timeToReadUnseen) { true }
            }
        case .unknown:
            insert(text, waiting: Self.timeToReadUnseen) { true }
        }
        report(.pasted(app: app.localizedName ?? ""))
    }

    private func insert(
        _ text: String, waiting patience: Duration = Paster.timeToRead,
        wasDelivered: @escaping @MainActor () -> Bool
    ) {
        isDelivering = true
        let contents = currentContents()
        pasteboard.prepareForNewContents(with: .currentHostOnly)
        let item = NSPasteboardItem()
        item.setString(text, forType: .string)
        item.setData(Data(), forType: Self.transient)
        pasteboard.writeObjects([item])
        let ownership = pasteboard.changeCount
        pressCommandV()
        reading.run(after: patience) { [weak self] in
            guard let self else { return }
            let arrived = wasDelivered()
            let isStillOurs = pasteboard.changeCount == ownership
            if arrived {
                if isStillOurs { giveBack(contents) }
            } else if isStillOurs {
                Log.note("the paste did not arrive, so the text is on the clipboard")
                copy(text)
                onUndelivered()
            } else {
                Log.note("the paste did not arrive, and something newer is on the clipboard")
            }
            isDelivering = false
            pasteNext()
            if !isBusy { onIdle() }
        }
    }

    private func currentContents() -> [[NSPasteboard.PasteboardType: Data]] {
        (pasteboard.pasteboardItems ?? []).map { item in
            item.types.reduce(into: [:]) { $0[$1] = item.data(forType: $1) }
        }
    }

    private func giveBack(_ contents: [[NSPasteboard.PasteboardType: Data]]) {
        pasteboard.prepareForNewContents(with: .currentHostOnly)
        pasteboard.writeObjects(
            contents.map { types in
                let item = NSPasteboardItem()
                for (type, data) in types { item.setData(data, forType: type) }
                return item
            })
    }

    private func pressCommandV() {
        let source = CGEventSource(stateID: .privateState)
        let vKey = CGKeyCode(KeyboardLayout.keyCode(for: "v") ?? Self.vOnQwerty)
        for isDown in [true, false] {
            let event = CGEvent(keyboardEventSource: source, virtualKey: vKey, keyDown: isDown)
            event?.flags = .maskCommand
            event?.setIntegerValueField(.eventSourceUserData, value: Self.eventMark)
            event?.post(tap: .cgSessionEventTap)
        }
    }
}
