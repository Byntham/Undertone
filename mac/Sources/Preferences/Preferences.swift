import CoreGraphics
import Foundation
import Observation
import Desktop

public enum Appearance: String, Codable, CaseIterable, Sendable {
    case system, light, dark
}

public struct WindowSpot: Codable, Equatable, Sendable {
    public let x: Double
    public let y: Double

    public init(x: Double, y: Double) {
        self.x = x
        self.y = y
    }
}

public struct Choices: Codable, Equatable, Sendable {
    public var hold: Shortcut? = .modifier(.rightCommand)
    public var toggle: Shortcut? = .chord(Chord(keyCode: 49, flags: .maskAlternate))
    public var cancel: Shortcut? = .chord(Chord(keyCode: 53, flags: []))
    public var microphoneID: String?
    public var soundVolume = 0.8
    public var appearance = Appearance.system
    public var windowSpots: [String: WindowSpot] = [:]
    public var finishedWelcome = false

    public init() {}

    public init(from decoder: any Decoder) throws {
        let saved = try decoder.container(keyedBy: CodingKeys.self)
        hold = try saved.decodeIfPresent(Shortcut.self, forKey: .hold)
        toggle = try saved.decodeIfPresent(Shortcut.self, forKey: .toggle)
        cancel = try saved.decodeIfPresent(Shortcut.self, forKey: .cancel)
        microphoneID = try saved.decodeIfPresent(String.self, forKey: .microphoneID)
        soundVolume = try saved.decodeIfPresent(Double.self, forKey: .soundVolume) ?? soundVolume
        appearance = try saved.decodeIfPresent(Appearance.self, forKey: .appearance) ?? appearance
        windowSpots =
            try saved.decodeIfPresent([String: WindowSpot].self, forKey: .windowSpots) ?? [:]
        finishedWelcome = try saved.decodeIfPresent(Bool.self, forKey: .finishedWelcome) ?? false
    }

    public var bindings: HotkeyBindings {
        HotkeyBindings(hold: hold, toggle: toggle, cancel: cancel)
    }
}

@MainActor
@Observable
public final class Preferences {
    private static let key = "choices"
    @ObservationIgnored private let defaults: UserDefaults

    public var choices: Choices {
        didSet { save() }
    }

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        let saved = defaults.data(forKey: Self.key)
        choices = saved.flatMap { try? JSONDecoder().decode(Choices.self, from: $0) } ?? Choices()
    }

    private func save() {
        do {
            defaults.set(try JSONEncoder().encode(choices), forKey: Self.key)
        } catch {
            Log.note("preferences could not be saved: \(error.localizedDescription)")
        }
    }
}
