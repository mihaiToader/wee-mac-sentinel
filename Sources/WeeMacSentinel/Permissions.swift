import AppKit
import ApplicationServices
import Carbon.HIToolbox

enum Permissions {
    /// Needed to watch and block input with an event tap.
    static var accessibility: Bool { AXIsProcessTrusted() }

    /// Needed on some macOS versions to see keystrokes from other apps.
    static var inputMonitoring: Bool { CGPreflightListenEventAccess() }

    static var allGranted: Bool { accessibility && inputMonitoring }

    /// When an app turns on Secure Keyboard Entry (Terminal, iTerm, password
    /// fields), macOS hides keystrokes from every event tap. Clicks are still seen.
    static var secureInputActive: Bool { IsSecureEventInputEnabled() }

    static func requestAll() {
        if !accessibility {
            let key = kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String
            _ = AXIsProcessTrustedWithOptions([key: true] as CFDictionary)
        }
        if !inputMonitoring {
            _ = CGRequestListenEventAccess()
        }
    }

    static func openAccessibilitySettings() {
        open("x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")
    }

    static func openInputMonitoringSettings() {
        open("x-apple.systempreferences:com.apple.preference.security?Privacy_ListenEvent")
    }

    private static func open(_ url: String) {
        if let url = URL(string: url) { NSWorkspace.shared.open(url) }
    }
}
