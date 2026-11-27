import SwiftUI
import AppKit
import Carbon
import MarkShotCore

@main
struct MarkShotApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @AppStorage(SettingsKeys.showMenuBarIcon) private var showMenuBarIcon = true

    var body: some Scene {
        MenuBarExtra("MarkShot", systemImage: "camera.viewfinder", isInserted: $showMenuBarIcon) {
            Button("Capture Region") { AppCoordinator.shared.capture(.region) }
            Button("Capture Window") { AppCoordinator.shared.capture(.window) }
            Button("Capture Full Screen") { AppCoordinator.shared.capture(.fullScreen) }
            Divider()
            Button("Open Image…") { AppCoordinator.shared.openImage() }
                .keyboardShortcut("o")
            Divider()
            Button("Settings…") { SettingsWindowController.shared.show() }
                .keyboardShortcut(",")
            Button("Quit") { NSApp.terminate(nil) }
        }
        .menuBarExtraStyle(.menu)
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    /// Whether macOS started the app as a login item (then it stays quiet even with the menu bar icon hidden).
    private var launchedAsLoginItem = false

    func applicationWillFinishLaunching(_ notification: Notification) {
        let event = NSAppleEventManager.shared().currentAppleEvent
        launchedAsLoginItem = event?.paramDescriptor(forKeyword: keyAEPropData)?.enumCodeValue
            == OSType(keyAELaunchedAsLogInItem)
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        // Captures left behind by a run that crashed or was killed. Done before the coordinator exists,
        // so no capture of this run can be in progress yet.
        TempCaptures.removeStale(in: FileManager.default.temporaryDirectory)
        // Create the coordinator at launch so the global hotkey is registered before the menu is opened.
        _ = AppCoordinator.shared
        // With the icon hidden, a launch by hand would otherwise show nothing at all.
        let showsIcon = UserDefaults.standard.object(forKey: SettingsKeys.showMenuBarIcon) as? Bool ?? true
        if !showsIcon && !launchedAsLoginItem { SettingsWindowController.shared.show() }
    }

    /// Opening the app while it runs (Finder, Spotlight, Dock) shows Settings: the way back when the menu bar
    /// icon is hidden.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        SettingsWindowController.shared.show()
        return false
    }

    /// Quit (menu bar extra or ⌘Q) skips the per-window close sheet, so ask once for all editors
    /// whose annotations or crop would be lost.
    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        let unsaved = AppCoordinator.shared.editors.filter { $0.commitAndCheckUnsaved() }.count
        guard unsaved > 0 else { return .terminateNow }
        NSApp.activate()
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = unsaved == 1
            ? "You have 1 screenshot with unsaved changes. Quit anyway?"
            : "You have \(unsaved) screenshots with unsaved changes. Quit anyway?"
        alert.addButton(withTitle: "Quit").hasDestructiveAction = true
        alert.addButton(withTitle: "Cancel")
        return alert.runModal() == .alertFirstButtonReturn ? .terminateNow : .terminateCancel
    }

    /// Windows are not closed on quit, so `windowWillClose` never runs: remove capture temp files here.
    func applicationWillTerminate(_ notification: Notification) {
        for editor in AppCoordinator.shared.editors { editor.deleteCaptureFile() }
    }
}
