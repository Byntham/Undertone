import CoreAudio
import Synchronization

final class Mixer: Sendable {
    private let energies = Mutex<[Float]>([])

    func mono(_ input: UnsafePointer<AudioBufferList>) -> [Float] {
        let channels = UnsafeMutableAudioBufferListPointer(UnsafeMutablePointer(mutating: input))
            .flatMap(Channel.all)
        guard channels.count > 1, let frames = channels.map(\.frames).min() else {
            return channels.first.map { channel in
                (0..<channel.frames).map { channel[$0] }
            } ?? []
        }
        let (before, after) = weights(of: channels, frames: frames)
        var mixed = [Float](repeating: 0, count: frames)
        for (index, channel) in channels.enumerated() where after[index] > 0 {
            let step = (after[index] - before[index]) / Float(frames)
            for frame in 0..<frames {
                mixed[frame] += channel[frame] * (before[index] + step * Float(frame + 1))
            }
        }
        return mixed
    }

    private func weights(of channels: [Channel], frames: Int) -> (before: [Float], after: [Float]) {
        energies.withLock { energies in
            if energies.count != channels.count {
                energies = [Float](repeating: 0, count: channels.count)
            }
            let before = Self.shares(of: energies)
            for (index, channel) in channels.enumerated() {
                energies[index] = (0..<frames).reduce(energies[index]) {
                    $0 + channel[$1] * channel[$1]
                }
            }
            let after = Self.shares(of: energies)
            return (before ?? after ?? energies, after ?? energies)
        }
    }

    private static func shares(of energies: [Float]) -> [Float]? {
        let total = energies.reduce(0, +)
        return total > 0 ? energies.map { $0 / total } : nil
    }
}

private struct Channel {
    let samples: UnsafeBufferPointer<Float>
    let offset: Int
    let stride: Int

    var frames: Int { samples.count / stride }

    subscript(frame: Int) -> Float { samples[frame * stride + offset] }

    static func all(in buffer: AudioBuffer) -> [Channel] {
        let count = Int(buffer.mNumberChannels)
        guard let data = buffer.mData, count > 0, buffer.mDataByteSize > 0 else { return [] }
        let samples = UnsafeBufferPointer(
            start: data.assumingMemoryBound(to: Float.self),
            count: Int(buffer.mDataByteSize) / MemoryLayout<Float>.size)
        return (0..<count).map { Channel(samples: samples, offset: $0, stride: count) }
    }
}
