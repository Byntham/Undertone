import AVFoundation
import Foundation
import Testing

@testable import Desktop

private let rate = 16_000

private func hears(_ samples: [Float]) -> Bool {
    SpeechDetector.hearsSpeech(in: samples, sampleRate: Double(rate))
}

private func spoken(_ words: String) throws -> [Float] {
    let url = FileManager.default.temporaryDirectory.appending(path: "\(UUID().uuidString).wav")
    defer { try? FileManager.default.removeItem(at: url) }
    let path = url.path(percentEncoded: false)
    let say = try Process.run(
        URL(filePath: "/usr/bin/say"),
        arguments: ["-o", path, "--data-format=LEI16@\(rate)", words])
    say.waitUntilExit()
    let file = try AVAudioFile(forReading: url)
    let buffer = try #require(
        AVAudioPCMBuffer(
            pcmFormat: file.processingFormat, frameCapacity: AVAudioFrameCount(file.length)))
    try file.read(into: buffer)
    let channel = try #require(buffer.floatChannelData?[0])
    return Array(UnsafeBufferPointer(start: channel, count: Int(buffer.frameLength)))
}

@Test(arguments: [0.4, 0.8, 3])
func noiseIsNotSpeech(seconds: Double) {
    let count = Int(seconds * Double(rate))
    var random = SystemRandomNumberGenerator()
    let hiss = (0..<count).map { _ in Float.random(in: -0.02...0.02, using: &random) }
    let hum = (0..<count).map { Float(sin(Double($0) * 2 * .pi * 120 / Double(rate))) * 0.05 }
    #expect(!hears(hiss))
    #expect(!hears(hum))
    #expect(!hears([Float](repeating: 0, count: count)))
}

@Test(arguments: ["Yes", "No", "Ship it"])
func shortWordsAreSpeechEvenWhenQuiet(words: String) throws {
    let samples = try spoken(words)
    #expect(hears(samples))
    #expect(hears(samples.map { $0 * 0.03 }))
}

@Test func speechAfterALongPauseIsFound() throws {
    let pause = [Float](repeating: 0, count: rate * 8)
    #expect(hears(pause + (try spoken("Ship it"))))
}
