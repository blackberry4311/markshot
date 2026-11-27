import SwiftUI
import AppKit
import MarkShotCore

/// `UserDefaults` keys read outside the Settings view too.
enum SettingsKeys {
    /// Whether the menu bar icon shows (default true). Read by `MarkShotApp` and at launch.
    static let showMenuBarIcon = "showMenuBarIcon"
    static let showMenuBarIconDefault = true
}

/// The Settings window's content: the three capture shortcuts, the macOS keys preset, launch at login and the
/// menu bar icon.
struct SettingsView: View {
    @ObservedObject var settings: AppSettings
    @AppStorage(SettingsKeys.showMenuBarIcon) private var showMenuBarIcon = SettingsKeys.showMenuBarIconDefault
    @State private var messages: [CaptureMode: String] = [:]
    @State private var launchAtLogin = false
    @State private var launchNeedsApproval = false
    @State private var launchError: String?

    private static let keyboardSettingsURL = URL(string: "x-apple.systempreferences:com.apple.Keyboard-Settings.extension")!

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 12) {
                ForEach(CaptureMode.allCases, id: \.self) { mode in
                    shortcutRow(mode)
                }
            }
            Button("Use macOS Screenshot Keys (⇧⌘4, ⇧⌘3)") {
                messages = [:]
                settings.useMacOSScreenshotKeys()
            }

            Divider()

            VStack(alignment: .leading, spacing: 8) {
                Toggle("Launch at login", isOn: Binding(get: { launchAtLogin }, set: setLaunchAtLogin))
                if launchNeedsApproval {
                    note("Allow MarkShot in System Settings → General → Login Items.")
                    Button("Open Login Items…") { LaunchAtLogin.openLoginItems() }
                }
                Toggle("Show icon in menu bar", isOn: $showMenuBarIcon)
                if !showMenuBarIcon {
                    note("To open Settings again, open MarkShot from Applications or Spotlight.")
                }
            }
        }
        .padding(20)
        .frame(width: 480, alignment: .leading)
        .fixedSize(horizontal: false, vertical: true)
        .onAppear(perform: readLaunchAtLogin)
        // Only the Settings window: the user may have approved the login item in System Settings meanwhile.
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.didBecomeKeyNotification)) { note in
            if SettingsWindowController.shared.owns(note.object as? NSWindow) { readLaunchAtLogin() }
        }
        // Refusal messages belong to one recording session: don't show them again when Settings reopens.
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.willCloseNotification)) { note in
            if SettingsWindowController.shared.owns(note.object as? NSWindow) { messages = [:] }
        }
        .alert("Couldn’t change Launch at login",
               isPresented: Binding(get: { launchError != nil }, set: { if !$0 { launchError = nil } }),
               actions: { Button("OK") {} },
               message: { Text(launchError ?? "") })
    }

    // MARK: - Shortcuts

    @ViewBuilder
    private func shortcutRow(_ mode: CaptureMode) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                Text(mode.title)
                    .frame(width: 150, alignment: .leading)
                ShortcutRecorder(mode: mode, binding: settings.hotkeys[mode],
                                 message: Binding(get: { messages[mode] }, set: { messages[mode] = $0 }))
                    .frame(width: 160, height: 24)
                Button {
                    messages[mode] = nil
                    _ = settings.assign(nil, to: mode)
                } label: {
                    Image(systemName: "xmark.circle.fill")
                }
                .buttonStyle(.borderless)
                .foregroundStyle(.secondary)
                .disabled(settings.hotkeys[mode] == nil)
                .help("Clear shortcut")
                .accessibilityLabel("Clear \(mode.title) shortcut")
            }
            Group {
                if let message = messages[mode] {
                    warning(message)
                }
                // A shortcut macOS still owns usually registers fine but never fires, so the conflict is the
                // useful explanation; the registration failure shows only when there is no conflict.
                if let conflict = settings.systemConflict(for: mode) {
                    warning("macOS uses this for “\(conflict.title)”. Turn it off in System Settings → Keyboard → Keyboard Shortcuts → Screenshots.")
                    Button("Open Keyboard Settings…") { NSWorkspace.shared.open(Self.keyboardSettingsURL) }
                } else if settings.failed.contains(mode) {
                    warning("Couldn’t register this shortcut. Another app may be using it.")
                }
            }
            .padding(.leading, 158)
        }
    }

    private func warning(_ text: String) -> some View {
        Label {
            Text(text).fixedSize(horizontal: false, vertical: true)
        } icon: {
            Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.yellow)
        }
        .font(.callout)
    }

    private func note(_ text: String) -> some View {
        Text(text)
            .font(.callout)
            .foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)
    }

    // MARK: - Launch at login

    private func readLaunchAtLogin() {
        launchNeedsApproval = LaunchAtLogin.requiresApproval
        // Registered but awaiting approval still counts as on: the switch shows what the user asked for, and
        // the note beside it says what is missing.
        launchAtLogin = LaunchAtLogin.isEnabled || launchNeedsApproval
    }

    private func setLaunchAtLogin(_ on: Bool) {
        do {
            try LaunchAtLogin.set(on)
        } catch {
            launchError = error.localizedDescription
        }
        readLaunchAtLogin()
    }
}
