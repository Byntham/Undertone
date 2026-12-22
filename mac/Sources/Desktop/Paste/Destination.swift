import AppKit

@MainActor
public protocol Destination: AnyObject {
    var pasteboard: NSPasteboard { get }
    func focus() -> Focus?
    func pressPaste()
}

public struct Focus {
    public enum Place {
        case text(before: Character?, after: Character?, contents: @MainActor () -> FieldContents?)
        case unknown
        case nowhere
    }

    public let app: String
    public let place: Place

    public init(app: String, place: Place) {
        self.app = app
        self.place = place
    }
}

public struct FieldContents: Equatable, Sendable {
    let length: Int
    let caret: Int
    let selected: Int

    public init(length: Int, caret: Int, selected: Int) {
        self.length = length
        self.caret = caret
        self.selected = selected
    }
}
