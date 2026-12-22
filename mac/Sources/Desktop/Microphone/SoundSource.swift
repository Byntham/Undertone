import Foundation

public enum SoundSource: Sendable {
    case device
    case file(URL)
}

protocol SoundStream: Sendable {
    func stop()
}
