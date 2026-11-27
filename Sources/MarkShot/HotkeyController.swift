import Foundation
import MarkShotCore

/// Registers the capture shortcuts with the system and keeps them in sync with the saved settings.
@MainActor
final class HotkeyController {
    private let action: (CaptureMode) -> Void
    private var registered: [CaptureMode: GlobalHotkey] = [:]
    private var current = CaptureHotkeys()
    private var isSuspended = false
    /// Modes whose shortcut the system refused (usually because another app already owns it).
    private(set) var failed: Set<CaptureMode> = []

    init(action: @escaping (CaptureMode) -> Void) {
        self.action = action
    }

    /// Replaces every registration with `hotkeys`. While suspended, only remembers them for `resume()`.
    func apply(_ hotkeys: CaptureHotkeys) {
        current = hotkeys
        guard !isSuspended else { return }
        register()
    }

    /// Releases all shortcuts (e.g. while the user records a new one, so the keys reach the recorder).
    func suspend() {
        isSuspended = true
        registered.removeAll()
    }

    /// Registers the latest hotkeys again.
    func resume() {
        isSuspended = false
        register()
    }

    private func register() {
        registered.removeAll()  // GlobalHotkey unregisters on deinit
        failed = []
        for mode in CaptureMode.allCases {
            guard let binding = current[mode] else { continue }
            let hotkey = GlobalHotkey(keyCode: UInt32(binding.keyCode), modifiers: binding.carbonModifiers) { [action] in
                action(mode)
            }
            if hotkey.isRegistered { registered[mode] = hotkey } else { failed.insert(mode) }
        }
    }
}
