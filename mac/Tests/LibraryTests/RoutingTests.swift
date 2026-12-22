import Bridge
import Testing

@testable import Library

private func settings(_ main: ProviderKind, _ backup: ProviderKind?) -> Bridge.Settings {
    func choice(_ provider: ProviderKind) -> ModelChoice {
        ModelChoice(provider: provider, model: "", reasoning: "low")
    }
    return Bridge.Settings(primary: choice(main), fallback: backup.map(choice), vocabulary: [])
}

@Test func theRoutingTextFollowsTheChosenModels() {
    #expect(
        settings(.codex, .antigravity).routing
            == "Recordings go to Codex. If it fails or is slow, they also go to Antigravity.")
    #expect(settings(.antigravity, nil).routing == "Recordings go to Antigravity.")
    #expect(settings(.codex, .codex).routing == "Recordings go to Codex.")
}
