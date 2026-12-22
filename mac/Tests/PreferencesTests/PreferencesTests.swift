import Foundation
import Testing

@testable import Preferences

private func decode(_ json: String) throws -> Choices {
    try JSONDecoder().decode(Choices.self, from: Data(json.utf8))
}

@Test func settingsAddedLaterDoNotResetSavedOnes() throws {
    let choices = try decode(#"{"finishedWelcome": true, "soundVolume": 0.25}"#)
    #expect(choices.finishedWelcome)
    #expect(choices.soundVolume == 0.25)
    #expect(choices.appearance == .system)
}

@Test func aClearedShortcutStaysCleared() throws {
    var choices = Choices()
    choices.hold = nil
    let saved = try JSONEncoder().encode(choices)
    #expect(try JSONDecoder().decode(Choices.self, from: saved) == choices)
}
