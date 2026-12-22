import AVFoundation
import AppKit
import ApplicationServices

@MainActor
public enum Permissions {
    public enum Pane: String {
        case microphone = "Privacy_Microphone"
        case accessibility = "Privacy_Accessibility"
    }

    public static var microphoneGranted: Bool {
        AVCaptureDevice.authorizationStatus(for: .audio) == .authorized
    }

    public static var accessibilityGranted: Bool { AXIsProcessTrusted() }

    public static func requestMicrophone() async -> Bool {
        if AVCaptureDevice.authorizationStatus(for: .audio) == .denied {
            openSettings(.microphone)
            return false
        }
        return await AVCaptureDevice.requestAccess(for: .audio)
    }

    public static func requestAccessibility() {
        let prompt = "AXTrustedCheckOptionPrompt" as CFString
        AXIsProcessTrustedWithOptions([prompt: true] as CFDictionary)
    }

    public static func openSettings(_ pane: Pane) {
        let address = "x-apple.systempreferences:com.apple.preference.security?\(pane.rawValue)"
        if let url = URL(string: address) { NSWorkspace.shared.open(url) }
    }
}
