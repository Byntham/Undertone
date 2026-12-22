import Testing

@testable import Desktop

@MainActor
@Test func thePasteKeyTypesVOnTheCurrentLayout() throws {
    let key = try #require(KeyboardLayout.keyCode(for: "v"))
    #expect(KeyboardLayout.character(for: key, withCommand: true) == "v")
}
