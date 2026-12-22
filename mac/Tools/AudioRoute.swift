import CoreAudio
import Foundation

let system = AudioObjectID(kAudioObjectSystemObject)
let routes: [(String, AudioObjectPropertySelector)] = [
    ("output", kAudioHardwarePropertyDefaultOutputDevice),
    ("alerts", kAudioHardwarePropertyDefaultSystemOutputDevice),
    ("input", kAudioHardwarePropertyDefaultInputDevice),
]

func address(
    _ selector: AudioObjectPropertySelector,
    _ scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal
) -> AudioObjectPropertyAddress {
    AudioObjectPropertyAddress(
        mSelector: selector, mScope: scope, mElement: kAudioObjectPropertyElementMain)
}

func number(_ selector: AudioObjectPropertySelector, of object: AudioObjectID) -> UInt32 {
    var address = address(selector)
    var value = UInt32(0)
    var size = UInt32(MemoryLayout<UInt32>.size)
    AudioObjectGetPropertyData(object, &address, 0, nil, &size, &value)
    return value
}

func isBuiltIn(_ device: AudioDeviceID) -> Bool {
    number(kAudioDevicePropertyTransportType, of: device) == kAudioDeviceTransportTypeBuiltIn
}

func devices() -> [AudioDeviceID] {
    var address = address(kAudioHardwarePropertyDevices)
    var size = UInt32(0)
    AudioObjectGetPropertyDataSize(system, &address, 0, nil, &size)
    var found = [AudioDeviceID](
        repeating: 0, count: Int(size) / MemoryLayout<AudioDeviceID>.size)
    AudioObjectGetPropertyData(system, &address, 0, nil, &size, &found)
    return found
}

func hasStreams(_ device: AudioDeviceID, _ scope: AudioObjectPropertyScope) -> Bool {
    var address = address(kAudioDevicePropertyStreams, scope)
    var size = UInt32(0)
    return AudioObjectGetPropertyDataSize(device, &address, 0, nil, &size) == noErr && size > 0
}

if CommandLine.arguments.contains("built-in") {
    for (name, selector) in routes {
        let scope =
            name == "input" ? kAudioObjectPropertyScopeInput : kAudioObjectPropertyScopeOutput
        guard var device = devices().first(where: { isBuiltIn($0) && hasStreams($0, scope) })
        else { continue }
        var address = address(selector)
        AudioObjectSetPropertyData(
            system, &address, 0, nil, UInt32(MemoryLayout<AudioDeviceID>.size), &device)
    }
    print("moved to this Mac; check with mac/drive audio")
    exit(0)
}

let elsewhere = routes.filter { !isBuiltIn(number($0.1, of: system)) }.map(\.0)
if elsewhere.isEmpty {
    print("audio stays on this Mac")
} else {
    print("STOP: \(elsewhere.joined(separator: ", ")) would use headphones or another device.")
    print("Someone may be wearing them. Run mac/drive audio built-in first.")
    exit(1)
}
