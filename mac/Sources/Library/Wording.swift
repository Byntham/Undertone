import Bridge

extension ProviderKind {
    public static let all: [ProviderKind] = [.antigravity, .codex]

    public var name: String {
        switch self {
        case .antigravity: "Antigravity"
        case .codex: "Codex"
        }
    }

    public var signInCommand: String {
        switch self {
        case .antigravity: "agy login"
        case .codex: "codex login"
        }
    }

    public var installPage: String {
        switch self {
        case .antigravity: "https://antigravity.google/docs/getting-started"
        case .codex: "https://developers.openai.com/codex/cli"
        }
    }
}

extension Failure {
    public var message: String {
        switch self {
        case .busy: "The model is busy"
        case .cancelled: "Cancelled"
        case .microphoneUnavailable: "No sound from the microphone"
        case .providerMissing: "The provider isn’t installed"
        case .providerOutdated: "The provider needs an update"
        case .quotaReached: "You’ve used up this model’s quota"
        case .recordingLost: "The recording is missing"
        case .refused: "The model couldn’t transcribe this"
        case .signedOut: "The provider is signed out"
        case .unclear: "Couldn’t make that out"
        case .timedOut: "The model took too long"
        case .unreachable: "Can’t reach the provider"
        }
    }
}

extension ProviderStatus {
    public var models: [Model] {
        switch self {
        case .ready(let models): models
        case .unavailable: []
        }
    }
}
