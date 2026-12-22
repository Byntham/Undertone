import AppKit
import ApplicationServices

struct FocusedField {
    struct Contents: Equatable {
        let length: Int
        let caret: CFIndex
        let selected: CFIndex
    }

    private static let textRoles: Set<String> = [
        kAXTextFieldRole, kAXTextAreaRole, kAXComboBoxRole, "AXSearchField",
    ]

    enum Target {
        case text(AXUIElement, spaceBefore: Bool, spaceAfter: Bool)
        case unknown
        case nowhere
    }

    static func target(in app: NSRunningApplication) -> Target {
        let element = AXUIElementCreateApplication(app.processIdentifier)
        AXUIElementSetMessagingTimeout(element, 0.3)
        guard let focused = copy(kAXFocusedUIElementAttribute, of: element) else {
            return app.bundleIdentifier == "com.apple.finder" ? .nowhere : .unknown
        }
        guard CFGetTypeID(focused) == AXUIElementGetTypeID() else { return .unknown }
        let field = unsafeDowncast(focused, to: AXUIElement.self)
        AXUIElementSetMessagingTimeout(field, 0.3)
        let role = copy(kAXRoleAttribute, of: field) as? String ?? ""
        var acceptsSelection = DarwinBoolean(false)
        AXUIElementIsAttributeSettable(
            field, kAXSelectedTextRangeAttribute as CFString, &acceptsSelection)
        if textRoles.contains(role) || acceptsSelection.boolValue {
            let isSecure =
                copy(kAXSubroleAttribute, of: field) as? String == kAXSecureTextFieldSubrole
            guard !isSecure, let caret = selection(in: field) else {
                return .text(field, spaceBefore: false, spaceAfter: false)
            }
            let before = character(at: caret.location - 1, in: field)
            let after = character(at: caret.location + caret.length, in: field)
            return .text(
                field,
                spaceBefore: before.map { !$0.isWhitespace && !"([{\"'“‘/@#".contains($0) }
                    ?? false,
                spaceAfter: after.map { $0.isLetter || $0.isNumber } ?? false)
        }
        return app.bundleIdentifier == "com.apple.finder" ? .nowhere : .unknown
    }

    static func contents(of field: AXUIElement) -> Contents? {
        AXUIElementSetMessagingTimeout(field, 0.3)
        guard let length = copy(kAXNumberOfCharactersAttribute, of: field) as? Int,
            let caret = selection(in: field)
        else { return nil }
        return Contents(length: length, caret: caret.location, selected: caret.length)
    }

    private static func selection(in field: AXUIElement) -> CFRange? {
        guard let selection = copy(kAXSelectedTextRangeAttribute, of: field),
            CFGetTypeID(selection) == AXValueGetTypeID()
        else { return nil }
        var range = CFRange()
        AXValueGetValue(unsafeDowncast(selection, to: AXValue.self), .cfRange, &range)
        return range
    }

    private static func character(at location: CFIndex, in field: AXUIElement) -> Character? {
        guard location >= 0 else { return nil }
        var range = CFRange(location: location, length: 1)
        guard let parameter = AXValueCreate(.cfRange, &range) else { return nil }
        var result: CFTypeRef?
        AXUIElementCopyParameterizedAttributeValue(
            field, kAXStringForRangeParameterizedAttribute as CFString, parameter, &result)
        return (result as? String)?.first
    }

    private static func copy(_ attribute: String, of element: AXUIElement) -> CFTypeRef? {
        var value: CFTypeRef?
        let status = AXUIElementCopyAttributeValue(element, attribute as CFString, &value)
        return status == .success ? value : nil
    }
}
