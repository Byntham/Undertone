import CoreAudio
import Foundation

public struct InputDevice: Identifiable, Hashable, Sendable {
    public let id: String
    public let name: String
    let deviceID: AudioDeviceID

    public static func all() -> [InputDevice] {
        deviceIDs().compactMap { device in
            guard hasInput(device),
                let uid = text(kAudioDevicePropertyDeviceUID, of: device),
                let name = text(kAudioObjectPropertyName, of: device)
            else { return nil }
            return InputDevice(id: uid, name: name, deviceID: device)
        }
    }

    public static func systemDefault() -> InputDevice? {
        var address = property(kAudioHardwarePropertyDefaultInputDevice)
        var device = AudioDeviceID(0)
        var size = UInt32(MemoryLayout<AudioDeviceID>.size)
        let status = AudioObjectGetPropertyData(
            AudioObjectID(kAudioObjectSystemObject), &address, 0, nil, &size, &device)
        return status == noErr ? all().first { $0.deviceID == device } : nil
    }

    private static func property(
        _ selector: AudioObjectPropertySelector,
        scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal
    ) -> AudioObjectPropertyAddress {
        AudioObjectPropertyAddress(
            mSelector: selector, mScope: scope, mElement: kAudioObjectPropertyElementMain)
    }

    private static func deviceIDs() -> [AudioDeviceID] {
        var address = property(kAudioHardwarePropertyDevices)
        let system = AudioObjectID(kAudioObjectSystemObject)
        var size = UInt32(0)
        guard AudioObjectGetPropertyDataSize(system, &address, 0, nil, &size) == noErr else {
            return []
        }
        var devices = [AudioDeviceID](
            repeating: 0, count: Int(size) / MemoryLayout<AudioDeviceID>.size)
        let status = AudioObjectGetPropertyData(system, &address, 0, nil, &size, &devices)
        return status == noErr ? devices : []
    }

    private static func hasInput(_ device: AudioDeviceID) -> Bool {
        var address = property(
            kAudioDevicePropertyStreams, scope: kAudioObjectPropertyScopeInput)
        var size = UInt32(0)
        return AudioObjectGetPropertyDataSize(device, &address, 0, nil, &size) == noErr && size > 0
    }

    private static func text(
        _ selector: AudioObjectPropertySelector, of device: AudioDeviceID
    ) -> String? {
        var address = property(selector)
        var value: Unmanaged<CFString>?
        var size = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
        let status = AudioObjectGetPropertyData(device, &address, 0, nil, &size, &value)
        return status == noErr ? value?.takeRetainedValue() as String? : nil
    }
}
