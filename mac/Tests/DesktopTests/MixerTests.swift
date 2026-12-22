import CoreAudio
import Testing

@testable import Desktop

private func mono(
    _ streams: [(channels: Int, samples: [Float])], with mixer: Mixer = Mixer()
) -> [Float] {
    let list = AudioBufferList.allocate(maximumBuffers: streams.count)
    defer { free(list.unsafeMutablePointer) }
    let held = streams.map { stream in
        let samples = UnsafeMutableBufferPointer<Float>.allocate(capacity: stream.samples.count)
        _ = samples.initialize(from: stream.samples)
        return samples
    }
    defer { held.forEach { $0.deallocate() } }
    for (index, stream) in streams.enumerated() {
        list[index] = AudioBuffer(held[index], numberOfChannels: stream.channels)
    }
    return mixer.mono(list.unsafePointer)
}

@Test func aMicrophoneOnAnyInputKeepsItsFullLevel() {
    let silent = (channels: 1, samples: [Float](repeating: 0, count: 2))
    #expect(mono([silent, (1, [0.5, -0.5])]) == [0.5, -0.5])
    #expect(mono([(1, [0.5, -0.5])] + Array(repeating: silent, count: 7)) == [0.5, -0.5])
    #expect(mono([(4, [0, 0, 0.5, 0, 0, 0, -0.5, 0])]) == [0.5, -0.5])
}

@Test func anInputThatSendsNothingDoesNotSilenceTheOthers() {
    #expect(mono([(1, []), (1, [0.5, -0.5])]) == [0.5, -0.5])
}

@Test func ordinaryMicrophonesAreUnchanged() {
    #expect(mono([(1, [0.1, 0.2, 0.3])]) == [0.1, 0.2, 0.3])
    #expect(mono([(2, [0.8, 0.8, -0.8, -0.8])]) == [0.8, -0.8])
    #expect(mono([(2, [0, 0, 0, 0])]) == [0, 0])
}

@Test func aSecondInputGettingLouderNeverMakesTheSoundJump() throws {
    let mixer = Mixer()
    let voice = (channels: 1, samples: [Float](repeating: 0.2, count: 256))
    let quiet = mono([voice, (1, [Float](repeating: 0.01, count: 256))], with: mixer)
    let loud = mono([voice, (1, [Float](repeating: -0.4, count: 256))], with: mixer)
    let first = try #require(loud.first)
    let last = try #require(loud.last)
    #expect(abs(first - (try #require(quiet.last))) < 0.01)
    #expect(last < 0)
    #expect(zip(loud, loud.dropFirst()).allSatisfy { abs($0 - $1) < 0.01 })
}
