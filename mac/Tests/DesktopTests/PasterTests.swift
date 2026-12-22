import AppKit
import Clock
import Testing

@testable import Desktop

@MainActor
private final class Field: Destination {
    enum Behaviour {
        case takesPaste(after: Duration)
        case ignoresPaste
        case freezes
        case isNowhere
    }

    let pasteboard = NSPasteboard(name: NSPasteboard.Name(UUID().uuidString))
    var text = ""
    var behaviour: Behaviour
    private var isFrozen = false

    init(_ behaviour: Behaviour) {
        self.behaviour = behaviour
        copy("What the user copied.")
    }

    func copy(_ text: String) {
        pasteboard.clearContents()
        pasteboard.setString(text, forType: .string)
    }

    var clipboard: String? { pasteboard.string(forType: .string) }

    func focus() -> Focus? {
        if case .isNowhere = behaviour { return Focus(app: "Finder", place: .nowhere) }
        return Focus(
            app: "Notes",
            place: .text(before: text.last, after: nil) { [weak self] in
                guard let self, !isFrozen else { return nil }
                return FieldContents(length: text.count, caret: text.count, selected: 0)
            })
    }

    func pressPaste() {
        switch behaviour {
        case .takesPaste(let delay):
            Task {
                await pause(for: delay)
                text += clipboard ?? ""
            }
        case .freezes: isFrozen = true
        case .ignoresPaste, .isNowhere: break
        }
    }
}

@MainActor
private final class Result {
    var outcomes: [Paster.Outcome] = []
    var undelivered = 0
}

@MainActor
private func paste(
    _ texts: [String], into field: Field, meanwhile: @escaping @MainActor () async -> Void = {}
) async -> Result {
    let paster = Paster(into: field)
    let result = Result()
    paster.onUndelivered = { result.undelivered += 1 }
    await withCheckedContinuation { finished in
        Task {
            for text in texts { paster.paste(text) { result.outcomes.append($0) } }
            await meanwhile()
            if paster.isBusy { paster.onIdle = { finished.resume() } } else { finished.resume() }
        }
    }
    withExtendedLifetime(paster) {}
    return result
}

@MainActor
@Suite struct PasterTests {
    @Test func theUsersClipboardComesBackWithEveryFormat() async {
        let field = Field(.takesPaste(after: .milliseconds(100)))
        let item = NSPasteboardItem()
        item.setString("Bold", forType: .string)
        item.setString("<b>Bold</b>", forType: .html)
        field.pasteboard.clearContents()
        field.pasteboard.writeObjects([item])
        let result = await paste(["Hello."], into: field)
        #expect(result.outcomes == [.pasted(app: "Notes")])
        #expect(field.text == "Hello.")
        #expect(field.clipboard == "Bold")
        #expect(field.pasteboard.string(forType: .html) == "<b>Bold</b>")
    }

    @Test func twoTextsAtOnceEachArriveOnceInOrder() async {
        let field = Field(.takesPaste(after: .milliseconds(200)))
        _ = await paste(["First.", "Second."], into: field)
        #expect(field.text == "First. Second.")
        #expect(field.clipboard == "What the user copied.")
    }

    @Test func textThatDidNotArriveStaysOnTheClipboard() async {
        let field = Field(.ignoresPaste)
        let result = await paste(["Hello."], into: field)
        #expect(field.clipboard == "Hello.")
        #expect(result.undelivered == 1)
    }

    @Test func aFrozenAppIsNotMistakenForADelivery() async {
        let field = Field(.freezes)
        let result = await paste(["Hello."], into: field)
        #expect(field.clipboard == "Hello.")
        #expect(result.undelivered == 1)
    }

    @Test func somethingCopiedDuringAPasteIsNeverOverwritten() async {
        for behaviour in [Field.Behaviour.takesPaste(after: .milliseconds(50)), .ignoresPaste] {
            let field = Field(behaviour)
            _ = await paste(["Hello."], into: field) {
                await pause(for: .milliseconds(200))
                field.copy("Something newer.")
            }
            #expect(field.clipboard == "Something newer.")
        }
    }

    @Test func withNowhereToPasteTheTextIsCopied() async {
        let field = Field(.isNowhere)
        let result = await paste(["Hello."], into: field)
        #expect(result.outcomes == [.copied])
        #expect(field.clipboard == "Hello.")
    }

    @Test(arguments: [
        ("", "Hi.", "Hi."), ("a", "Hi.", " Hi."), (" ", "Hi.", "Hi."), ("(", "Hi.", "Hi."),
        (".", "Hi.", " Hi."), ("\n", "Hi.", "Hi."),
    ])
    func aSpaceIsAddedOnlyWhereItIsNeeded(before: String, text: String, expected: String) {
        #expect(Paster.spaced(text, after: before.last, before: nil) == expected)
    }

    @Test func aSpaceKeepsTheTextFromRunningIntoTheNextWord() {
        #expect(Paster.spaced("Hi", after: nil, before: "x") == "Hi ")
        #expect(Paster.spaced("Hi", after: nil, before: ",") == "Hi")
    }
}
