import Carbon.HIToolbox

public enum KeyboardLayout {
    public static func character(for keyCode: Int64, withCommand: Bool = false) -> String? {
        guard
            let source = TISCopyCurrentASCIICapableKeyboardLayoutInputSource()?.takeRetainedValue(),
            let property = TISGetInputSourceProperty(source, kTISPropertyUnicodeKeyLayoutData)
        else { return nil }
        let data = Unmanaged<CFData>.fromOpaque(property).takeUnretainedValue()
        let modifiers = withCommand ? UInt32(cmdKey >> 8) : 0
        var deadKeys = UInt32(0)
        var length = 0
        var characters = [UniChar](repeating: 0, count: 4)
        let status = CFDataGetBytePtr(data)?.withMemoryRebound(
            to: UCKeyboardLayout.self, capacity: 1
        ) { layout in
            UCKeyTranslate(
                layout, UInt16(keyCode), UInt16(kUCKeyActionDisplay), modifiers,
                UInt32(LMGetKbdType()), OptionBits(kUCKeyTranslateNoDeadKeysMask), &deadKeys,
                characters.count, &length, &characters)
        }
        guard status == noErr, length > 0 else { return nil }
        return String(utf16CodeUnits: characters, count: length)
    }

    static func keyCode(for character: String) -> Int64? {
        (0..<Int64(128)).first { self.character(for: $0, withCommand: true) == character }
    }
}
