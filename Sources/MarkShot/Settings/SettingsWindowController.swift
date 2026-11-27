import AppKit
import SwiftUI

/// The single Settings window, created on first show and reused. While it is open the app is `.regular`
/// (see `AppCoordinator.updateActivationPolicy()`), so the window can take focus and has a main menu.
@MainActor
final class SettingsWindowController: NSObject, NSWindowDelegate {
    static let shared = SettingsWindowController()

    private var window: NSWindow?
    /// True from `show()` until the window closes. Read by the coordinator's activation policy.
    private(set) var isOpen = false

    private override init() { super.init() }

    /// Whether `window` is the Settings window.
    func owns(_ window: NSWindow?) -> Bool { window != nil && window === self.window }

    func show() {
        let window = self.window ?? makeWindow()
        isOpen = true
        AppCoordinator.shared.updateActivationPolicy()
        NSApp.activate()
        window.makeKeyAndOrderFront(nil)
    }

    /// Closes the window if it is open (Close All Windows, ⌘Q). `windowWillClose` does the rest.
    func close() {
        guard isOpen else { return }
        window?.close()
    }

    private func makeWindow() -> NSWindow {
        let hosting = NSHostingController(rootView: SettingsView(settings: .shared))
        hosting.sizingOptions = .preferredContentSize
        let window = SettingsWindow(contentViewController: hosting)
        window.title = "MarkShot Settings"
        window.styleMask = [.titled, .closable]
        window.isReleasedWhenClosed = false
        window.delegate = self
        window.layoutIfNeeded()
        window.center()
        self.window = window
        return window
    }

    /// `NSWindow.didBecomeKeyNotification`, via the delegate. A macOS screenshot shortcut may have been turned
    /// off in System Settings meanwhile: re-read them and register MarkShot's shortcuts again, so a freed one
    /// starts working and its warning goes away.
    func windowDidBecomeKey(_ notification: Notification) {
        AppSettings.shared.refreshSystemShortcuts()
        AppSettings.shared.reapply()
    }

    func windowWillClose(_ notification: Notification) {
        isOpen = false
        AppCoordinator.shared.updateActivationPolicy()
    }
}

/// Offers key equivalents to a focused shortcut recorder first, so a ⌘-chord being recorded never reaches the
/// main menu, whether or not the SwiftUI hosting view passes key equivalents down to its AppKit subviews.
private final class SettingsWindow: NSWindow {
    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        if let recorder = firstResponder as? ShortcutRecorderView, recorder.isRecording,
           recorder.performKeyEquivalent(with: event) {
            return true
        }
        return super.performKeyEquivalent(with: event)
    }
}
