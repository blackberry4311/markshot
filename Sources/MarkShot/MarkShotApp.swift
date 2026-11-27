import SwiftUI
import AppKit
import MarkShotCore

@main
struct MarkShotApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

    var body: some Scene {
        MenuBarExtra("MarkShot", systemImage: "camera.viewfinder") {
            Button("Capture Region") { AppCoordinator.shared.capture(.region) }
            Button("Capture Window") { AppCoordinator.shared.capture(.window) }
            Button("Capture Full Screen") { AppCoordinator.shared.capture(.fullScreen) }
            Divider()
            Button("Open Image…") { AppCoordinator.shared.openImage() }
                .keyboardShortcut("o")
            Button("Quit") { NSApp.terminate(nil) }
        }
        .menuBarExtraStyle(.menu)
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        // Captures left behind by a run that crashed or was killed. Done before the coordinator exists,
        // so no capture of this run can be in progress yet.
        TempCaptures.removeStale(in: FileManager.default.temporaryDirectory)
        // Create the coordinator at launch so the global hotkey is registered before the menu is opened.
        _ = AppCoordinator.shared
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
