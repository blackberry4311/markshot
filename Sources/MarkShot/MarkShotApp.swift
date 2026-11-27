import SwiftUI
import AppKit
import MarkShotCore

@main
struct MarkShotApp: App {
    var body: some Scene {
        MenuBarExtra("MarkShot", systemImage: "camera.viewfinder") {
            Button("Quit") { NSApp.terminate(nil) }
        }
        .menuBarExtraStyle(.menu)
    }
}
