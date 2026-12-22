import AppKit
import ApplicationServices

enum FocusedField {
    private static let textRoles: Set<String> = [
        kAXTextFieldRole, kAXTextAreaRole, kAXComboBoxRole, "AXSearchField",
    ]

    static func place(in app: NSRunningApplication) -> Focus.Place {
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
            let caret = isSecure ? nil : selection(in: field)
            return .text(
                before: caret.flatMap { character(at: $0.location - 1, in: field) },
                after: caret.flatMap { character(at: $0.location + $0.length, in: field) },
                contents: { contents(of: field) })
        }
        return app.bundleIdentifier == "com.apple.finder" ? .nowhere : .unknown
    }

    private static func contents(of field: AXUIElement) -> FieldContents? {
        AXUIElementSetMessagingTimeout(field, 0.3)
        guard let length = copy(kAXNumberOfCharactersAttribute, of: field) as? Int,
            let caret = selection(in: field)
        else { return nil }
        return FieldContents(length: length, caret: caret.location, selected: caret.length)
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
