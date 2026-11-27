import AppKit
import CoreGraphics

/// Without Screen Recording access `screencapture` silently returns only the desktop, so check first.
enum ScreenRecordingPermission {
    private static let requestedKey = "didRequestScreenRecordingAccess"
    private static let settingsURL =
        URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture")!

    /// True if capture may proceed. The first time access is missing, asks via the system prompt;
    /// afterwards shows an alert that links to System Settings.
    @MainActor
    static func ensure() -> Bool {
        if CGPreflightScreenCaptureAccess() { return true }

        let defaults = UserDefaults.standard
        if !defaults.bool(forKey: requestedKey) {
            defaults.set(true, forKey: requestedKey)
            // Shows the system prompt (which itself links to System Settings).
            return CGRequestScreenCaptureAccess()
        }

        NSApp.activate()
        let alert = NSAlert()
        alert.messageText = "MarkShot needs Screen Recording permission"
        alert.informativeText = "Allow MarkShot in System Settings → Privacy & Security → Screen Recording, "
            + "then try again. You may need to quit and reopen MarkShot."
        alert.addButton(withTitle: "Open System Settings")
        alert.addButton(withTitle: "Cancel")
        if alert.runModal() == .alertFirstButtonReturn {
            NSWorkspace.shared.open(settingsURL)
        }
        return false
    }
}
