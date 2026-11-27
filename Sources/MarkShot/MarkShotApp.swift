import SwiftUI
import AppKit
import Carbon
import MarkShotCore

@main
struct MarkShotApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @AppStorage(SettingsKeys.showMenuBarIcon) private var showMenuBarIcon = SettingsKeys.showMenuBarIconDefault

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
    /// Read from the launch ('oapp') Apple event, which is current only during `applicationDidFinishLaunching`
    /// (it is still nil in `applicationWillFinishLaunching`).
    private static func launchedAsLoginItem() -> Bool {
        guard let event = NSAppleEventManager.shared().currentAppleEvent,
              event.eventID == AEEventID(kAEOpenApplication) else { return false }
        return event.paramDescriptor(forKeyword: keyAEPropData)?.enumCodeValue == OSType(keyAELaunchedAsLogInItem)
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        // First, while the launch Apple event is still the current one.
        let launchedAsLoginItem = Self.launchedAsLoginItem()
        // Temporary capture files and share folders left behind by a run that crashed, was killed, or quit
        // after sharing. Done before the coordinator exists, so none of this run's can be in use yet.
        TempCaptures.removeStale(in: FileManager.default.temporaryDirectory)
        // Create the coordinator at launch so the global hotkey is registered before the menu is opened.
        _ = AppCoordinator.shared
        // With the icon hidden, a launch by hand would otherwise show nothing at all.
        if !SettingsKeys.showsMenuBarIcon && !launchedAsLoginItem { SettingsWindowController.shared.show() }
    }

    /// Opening the app while it runs (Finder, Spotlight, Dock) with no window showing opens Settings: the way
    /// back when the menu bar icon is hidden. With a window already open (an editor or Settings), return true
    /// so AppKit brings the existing windows forward instead.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if flag { return true }
        SettingsWindowController.shared.show()
        return false
    }

    /// Quit (menu bar extra or ⌘Q) skips the per-window close sheet, so ask once for all editors
    /// whose annotations or crop would be lost.
    /// Floating thumbnails are resolved only once quitting is certain, so a cancelled quit never loses one:
    /// - Auto-save on: they are saved first (a failed save must be able to cancel the quit). If one couldn't be
    ///   saved, quitting is cancelled before the editors are considered: that capture opens in an editor
    ///   showing why. Then every editor is auto-saved with no prompt (before `applicationWillTerminate` deletes
    ///   the capture temp files). If any save fails, quitting is cancelled: the saved editors close, the failed
    ///   ones stay open, and one alert says how many failed and why.
    /// - Auto-save off: the editors' prompt runs as before, with the thumbnails' timers paused while it shows;
    ///   the thumbnails are discarded (their dismissal rule) only when the answer is Quit.
    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        let thumbnails = ThumbnailController.shared
        if SettingsKeys.autoSavesOnClose {
            guard thumbnails.resolveAllForQuit() else { return .terminateCancel }
            return autoSaveBeforeQuit()
        }
        let unsaved = AppCoordinator.shared.editors.filter { $0.commitAndCheckUnsaved() }.count
        guard unsaved > 0 else {
            thumbnails.discardAll()
            return .terminateNow
        }
        NSApp.activate()
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = unsaved == 1
            ? "You have 1 screenshot with unsaved changes. Quit anyway?"
            : "You have \(unsaved) screenshots with unsaved changes. Quit anyway?"
        alert.addButton(withTitle: "Quit").hasDestructiveAction = true
        alert.addButton(withTitle: "Cancel")
        thumbnails.pauseTimers()
        guard alert.runModal() == .alertFirstButtonReturn else {
            thumbnails.resumeTimers()
            return .terminateCancel
        }
        thumbnails.discardAll()
        return .terminateNow
    }

    private func autoSaveBeforeQuit() -> NSApplication.TerminateReply {
        var saved: [EditorWindowController] = []
        var errors: [Error] = []
        for editor in AppCoordinator.shared.editors {
            switch editor.autoSaveIfNeeded() {
            case .success: saved.append(editor)
            case .failure(let error): errors.append(error)
            }
        }
        guard let firstError = errors.first else { return .terminateNow }
        // Already saved, so `close()` (which skips the close gate) loses nothing and writes nothing again. One
        // with a sheet attached (e.g. the Save panel) stays open rather than closing underneath it.
        for editor in saved where editor.window?.attachedSheet == nil { editor.window?.close() }
        NSApp.activate()
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = errors.count == 1
            ? "Couldn’t save 1 screenshot"
            : "Couldn’t save \(errors.count) screenshots"
        alert.informativeText = AutoSaveFailure.explanation(of: firstError)
            + "\n\nMarkShot didn’t quit, so nothing is lost. "
            + (errors.count == 1
                ? "Save it elsewhere with ⌘S, or turn off auto-save in Settings."
                : "Save them elsewhere with ⌘S, or turn off auto-save in Settings.")
        alert.runModal()
        return .terminateCancel
    }

    /// Windows are not closed on quit, so `windowWillClose` never runs: remove capture temp files here (and any
    /// thumbnail's, though `applicationShouldTerminate` normally resolved them all).
    func applicationWillTerminate(_ notification: Notification) {
        ThumbnailController.shared.discardAll()
        for editor in AppCoordinator.shared.editors { editor.deleteCaptureFile() }
    }
}
