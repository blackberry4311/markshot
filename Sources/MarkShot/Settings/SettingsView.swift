import SwiftUI
import AppKit
import MarkShotCore

/// `UserDefaults` keys read outside the Settings view too.
enum SettingsKeys {
    /// Whether the menu bar icon shows (default true). Read by `MarkShotApp` and at launch.
    static let showMenuBarIcon = "showMenuBarIcon"
    static let showMenuBarIconDefault = true
    /// Whether closing an editor (and quitting) saves screenshots to the macOS screenshot folder (default false).
    /// Read by the editor's close gate and the quit handler.
    static let autoSaveOnClose = "autoSaveOnClose"
    static let autoSaveOnCloseDefault = false
    /// Whether a capture shows a floating thumbnail instead of opening the editor at once (default true).
    /// Read by the capture flow.
    static let showFloatingThumbnail = "showFloatingThumbnail"
    static let showFloatingThumbnailDefault = true

    /// The current auto-save setting, or its default when never set. The one reader outside the Settings view.
    static var autoSavesOnClose: Bool { bool(autoSaveOnClose, default: autoSaveOnCloseDefault) }
    /// The current floating thumbnail setting, or its default when never set. The one reader outside Settings.
    static var showsFloatingThumbnail: Bool { bool(showFloatingThumbnail, default: showFloatingThumbnailDefault) }
    /// The current menu bar icon setting, or its default when never set.
    static var showsMenuBarIcon: Bool { bool(showMenuBarIcon, default: showMenuBarIconDefault) }

    private static func bool(_ key: String, default value: Bool) -> Bool {
        UserDefaults.standard.object(forKey: key) as? Bool ?? value
    }
}

/// The Settings window's content: the three capture shortcuts, the macOS keys preset, launch at login, the
/// menu bar icon, auto-save on close and the floating thumbnail.
struct SettingsView: View {
    @ObservedObject var settings: AppSettings
    @AppStorage(SettingsKeys.showMenuBarIcon) private var showMenuBarIcon = SettingsKeys.showMenuBarIconDefault
    @AppStorage(SettingsKeys.autoSaveOnClose) private var autoSaveOnClose = SettingsKeys.autoSaveOnCloseDefault
    @AppStorage(SettingsKeys.showFloatingThumbnail) private var showFloatingThumbnail =
        SettingsKeys.showFloatingThumbnailDefault
    /// Display name of the macOS screenshot folder; re-read whenever the Settings window becomes key.
    @State private var screenshotFolderName = ""
    /// Where saving goes now (the chosen folder, or the macOS one); re-read with the folder name.
    @State private var saveFolder: SaveLocation.Resolved?
    /// The folder chosen in Settings, nil for the macOS screenshot folder.
    @State private var customFolderPath: String?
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
                Toggle("Save screenshots when closing the editor", isOn: $autoSaveOnClose)
                saveFolderRow
                note("Saved to \(saveFolderName) as “Screenshot <date> at <time>.png”.")
                Toggle("Show floating thumbnail after a capture", isOn: $showFloatingThumbnail)
                // The folder name is re-read when Settings becomes key; the auto-save toggle above updates
                // this caption as soon as it changes, since both read the same stored value.
                note(autoSaveOnClose
                     ? "If you ignore it, it’s saved to \(saveFolderName)."
                     : "If you ignore it, it’s discarded. Turn on ‘Save screenshots when closing the editor’ to keep it.")
            }

            Divider()

            HStack {
                note("⌘Q closes MarkShot’s windows and keeps it in the menu bar. To quit, use this button, ⌥⌘Q, or the menu bar icon.")
                Spacer()
                Button("Quit MarkShot") { NSApp.terminate(nil) }
            }
        }
        .padding(20)
        .frame(width: 480, alignment: .leading)
        .fixedSize(horizontal: false, vertical: true)
        .onAppear {
            readLaunchAtLogin()
            readScreenshotFolder()
        }
        // Only the Settings window: the user may have approved the login item or changed the screenshot folder
        // (⇧⌘5 Options) meanwhile.
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.didBecomeKeyNotification)) { note in
            if SettingsWindowController.shared.owns(note.object as? NSWindow) {
                readLaunchAtLogin()
                readScreenshotFolder()
            }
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

    // MARK: - Save folder

    private var macOSFolderTitle: String { "macOS Screenshot Folder (\(screenshotFolderName))" }

    private var saveFolderName: String {
        saveFolder.map { FileManager.default.displayName(atPath: $0.url.path) } ?? screenshotFolderName
    }

    /// "Save to:" with a menu: the macOS screenshot folder, the chosen folder, Choose…. Used by auto-save, the
    /// thumbnail and both Save… panels. A chosen folder that isn't there gets a warning; saving falls back.
    @ViewBuilder
    private var saveFolderRow: some View {
        HStack(spacing: 8) {
            Text("Save to:")
            Menu(customFolderPath.map { FileManager.default.displayName(atPath: $0) } ?? macOSFolderTitle) {
                // Toggles, so the folder in use has a checkmark.
                Toggle(macOSFolderTitle, isOn: Binding(get: { customFolderPath == nil },
                                                       set: { if $0 { setCustomFolder(nil) } }))
                if let customFolderPath {
                    Toggle(FileManager.default.displayName(atPath: customFolderPath),
                           isOn: Binding(get: { true }, set: { _ in }))
                }
                Divider()
                Button("Choose…") { chooseFolder() }
            }
            .fixedSize()
        }
        if let customFolderPath, saveFolder?.customMissing == true {
            warning("“\(FileManager.default.displayName(atPath: customFolderPath))” isn’t available; saving to \(screenshotFolderName) instead.")
        }
    }

    private func chooseFolder() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.canCreateDirectories = true
        panel.allowsMultipleSelection = false
        panel.prompt = "Choose"
        panel.message = "Choose where MarkShot saves screenshots."
        panel.directoryURL = SaveFolder.current()
        let done: (NSApplication.ModalResponse) -> Void = { response in
            if response == .OK, let url = panel.url { setCustomFolder(url.path) }
        }
        if let window = NSApp.windows.first(where: { SettingsWindowController.shared.owns($0) }) {
            panel.beginSheetModal(for: window, completionHandler: done)
        } else {
            done(panel.runModal())
        }
    }

    private func setCustomFolder(_ path: String?) {
        SaveFolder.customPath = path
        readScreenshotFolder()
    }

    private func readScreenshotFolder() {
        screenshotFolderName = FileManager.default.displayName(atPath: ScreenshotFolder.current().path)
        customFolderPath = SaveFolder.customPath
        saveFolder = SaveFolder.resolved()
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
