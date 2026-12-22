import CoreAudio
import Foundation

final class InputStream: SoundStream {
    typealias Receive = @Sendable ([Float], Double) -> Void

    private let device: AudioDeviceID
    private let queue = DispatchQueue(label: "microphone", qos: .userInteractive)
    private let procedure: AudioDeviceIOProcID
    private let onLoss:
        @convention(block) @Sendable (UInt32, UnsafePointer<AudioObjectPropertyAddress>) -> Void
    private static let alive = AudioObjectPropertyAddress(
        mSelector: kAudioDevicePropertyDeviceIsAlive,
        mScope: kAudioObjectPropertyScopeGlobal,
        mElement: kAudioObjectPropertyElementMain)

    init(
        device: AudioDeviceID, receive: @escaping Receive, onLoss: @escaping @Sendable () -> Void
    ) throws {
        self.device = device
        self.onLoss = { _, _ in onLoss() }
        var procedure: AudioDeviceIOProcID?
        let status = AudioDeviceCreateIOProcIDWithBlock(&procedure, device, queue) {
            _, input, _, _, _ in
            guard let rate = Self.sampleRate(of: device) else { return }
            receive(Self.mono(input), rate)
        }
        guard status == noErr, let procedure else { throw MicrophoneError.unavailable }
        self.procedure = procedure
        var alive = Self.alive
        AudioObjectAddPropertyListenerBlock(device, &alive, queue, self.onLoss)
        guard AudioDeviceStart(device, procedure) == noErr else {
            stop()
            throw MicrophoneError.unavailable
        }
    }

    func stop() {
        var alive = Self.alive
        AudioObjectRemovePropertyListenerBlock(device, &alive, queue, onLoss)
        AudioDeviceStop(device, procedure)
        AudioDeviceDestroyIOProcID(device, procedure)
        queue.sync {}
    }

    private static func sampleRate(of device: AudioDeviceID) -> Double? {
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyStreamFormat,
            mScope: kAudioObjectPropertyScopeInput,
            mElement: kAudioObjectPropertyElementMain)
        var format = AudioStreamBasicDescription()
        var size = UInt32(MemoryLayout<AudioStreamBasicDescription>.size)
        let status = AudioObjectGetPropertyData(device, &address, 0, nil, &size, &format)
        return status == noErr && format.mSampleRate > 0 ? format.mSampleRate : nil
    }

    private static func mono(_ input: UnsafePointer<AudioBufferList>) -> [Float] {
        let buffers = UnsafeMutableAudioBufferListPointer(UnsafeMutablePointer(mutating: input))
        guard let first = buffers.first, let data = first.mData, first.mNumberChannels > 0 else {
            return []
        }
        let channels = Int(first.mNumberChannels)
        let count = Int(first.mDataByteSize) / MemoryLayout<Float>.size
        let samples = UnsafeBufferPointer(
            start: data.assumingMemoryBound(to: Float.self), count: count)
        guard channels > 1 else { return Array(samples) }
        return stride(from: 0, to: count - channels + 1, by: channels).map { frame in
            samples[frame..<(frame + channels)].reduce(0, +) / Float(channels)
        }
    }
}
