import Foundation

struct Tone {
    struct Note {
        let frequency: Double
        let start: Double
        let length: Double
        let loudness: Double
    }

    private static let sampleRate = 44_100
    let notes: [Note]

    func wave() -> Data {
        let seconds = notes.map { $0.start + $0.length }.max() ?? 0
        let samples = (0..<Int(seconds * Double(Self.sampleRate))).map { index in
            let time = Double(index) / Double(Self.sampleRate)
            return notes.reduce(0) { $0 + Self.level(of: $1, at: time) }
        }
        return Self.header(sampleCount: samples.count)
            + samples.reduce(into: Data()) { data, sample in
                let clipped = Int16(max(-1, min(1, sample)) * Double(Int16.max))
                data.append(littleEndian: clipped)
            }
    }

    private static func level(of note: Note, at time: Double) -> Double {
        let elapsed = time - note.start
        guard elapsed >= 0, elapsed < note.length else { return 0 }
        let attack = min(1, elapsed / 0.002)
        let release = min(1, (note.length - elapsed) / 0.04)
        let ring = exp(-elapsed * 6 / note.length)
        let knock = exp(-elapsed * 70)
        let phase = 2 * Double.pi * note.frequency * elapsed
        let wood =
            sin(phase) * ring + 0.35 * sin(3.93 * phase) * knock + 0.12 * sin(9.2 * phase) * knock
        let thud = 0.5 * sin(2 * Double.pi * 95 * elapsed) * exp(-elapsed * 45)
        return note.loudness * attack * release * (wood + thud)
    }

    private static func header(sampleCount: Int) -> Data {
        let byteCount = UInt32(sampleCount * 2)
        var data = Data("RIFF".utf8)
        data.append(littleEndian: 36 + byteCount)
        data.append(Data("WAVEfmt ".utf8))
        data.append(littleEndian: UInt32(16))
        data.append(littleEndian: UInt16(1))
        data.append(littleEndian: UInt16(1))
        data.append(littleEndian: UInt32(sampleRate))
        data.append(littleEndian: UInt32(sampleRate * 2))
        data.append(littleEndian: UInt16(2))
        data.append(littleEndian: UInt16(16))
        data.append(Data("data".utf8))
        data.append(littleEndian: byteCount)
        return data
    }
}

extension Data {
    fileprivate mutating func append<T: FixedWidthInteger>(littleEndian value: T) {
        Swift.withUnsafeBytes(of: value.littleEndian) { append(contentsOf: $0) }
    }
}
