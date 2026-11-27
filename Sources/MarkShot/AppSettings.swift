import Foundation
import MarkShotCore

/// The app's user settings. Owns the capture shortcuts (loaded from and saved to `UserDefaults`) and the
/// `HotkeyController` that registers them. Creating `shared` registers the saved shortcuts; the controller's action
/// calls `AppCoordinator.shared` only when a key is pressed, so the two singletons don't depend on each other at init.
@MainActor
final class AppSettings: ObservableObject {
    static let shared = AppSettings()

    @Published private(set) var hotkeys: CaptureHotkeys
    @Published private(set) var failed: Set<CaptureMode> = []
    @Published private(set) var systemShortcuts: [SystemScreenshotShortcut: HotkeyBinding] = [:]

    private let store = HotkeySettingsStore(defaults: .standard)
    private let controller: HotkeyController

    private init() {
        controller = HotkeyController { mode in AppCoordinator.shared.capture(mode) }
        hotkeys = store.load()  // never writes: with nothing stored this is ⌃⇧4 for region, as in v0.5
        controller.apply(hotkeys)
        failed = controller.failed
        refreshSystemShortcuts()
    }

    /// Sets (or clears) a mode's shortcut. On `.ok` it is saved, registered and published.
    func assign(_ binding: HotkeyBinding?, to mode: CaptureMode) -> CaptureHotkeys.AssignResult {
        let result = hotkeys.assigning(binding, to: mode)
        if case .ok(let updated) = result { update(updated) }
        return result
    }

    /// Takes over ⇧⌘4 (region) and ⇧⌘3 (full screen).
    func useMacOSScreenshotKeys() {
        update(hotkeys.applyingMacOSPreset())
    }

    /// Re-reads which macOS screenshot shortcuts are enabled.
    func refreshSystemShortcuts() {
        let domain = "com.apple.symbolichotkeys" as CFString
        CFPreferencesAppSynchronize(domain)
        let value = CFPreferencesCopyAppValue("AppleSymbolicHotKeys" as CFString, domain)
        systemShortcuts = SystemScreenshotShortcuts.enabledBindings(from: value as? [String: Any])
    }

    /// The enabled macOS screenshot shortcut that uses the same keys as `mode`'s shortcut, if any.
    func systemConflict(for mode: CaptureMode) -> SystemScreenshotShortcut? {
        guard let binding = hotkeys[mode] else { return nil }
        return SystemScreenshotShortcuts.conflict(for: binding, in: systemShortcuts)
    }

    /// Registers the current shortcuts again, e.g. after one was freed in System Settings.
    func reapply() {
        controller.apply(hotkeys)
        failed = controller.failed
    }

    /// Call while a shortcut recorder is listening, so the current shortcuts don't fire.
    func beginRecording() { controller.suspend() }

    func endRecording() {
        controller.resume()
        failed = controller.failed
    }

    private func update(_ updated: CaptureHotkeys) {
        store.save(updated)
        controller.apply(updated)
        hotkeys = updated
        failed = controller.failed
    }
}
