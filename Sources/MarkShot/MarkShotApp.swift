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

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        // Create the coordinator at launch so the global hotkey is registered before the menu is opened.
        _ = AppCoordinator.shared
    }
}
