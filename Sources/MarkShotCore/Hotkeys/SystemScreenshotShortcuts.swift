/// macOS's own screenshot shortcuts, identified by their `AppleSymbolicHotKeys` IDs.
public enum SystemScreenshotShortcut: Int, CaseIterable, Sendable {
    case saveScreen = 28
    case copyScreen = 29
    case saveArea = 30
    case copyArea = 31
    case options = 184

    /// The name System Settings shows for this shortcut.
    public var title: String {
        switch self {
        case .saveScreen: "Save picture of screen as a file"
        case .copyScreen: "Copy picture of screen to the clipboard"
        case .saveArea: "Save picture of selected area as a file"
        case .copyArea: "Copy picture of selected area to the clipboard"
        case .options: "Screenshot and recording options"
        }
    }

    /// The shortcut macOS ships with, used when the preferences don't override it.
    public var defaultBinding: HotkeyBinding {
        switch self {
        case .saveScreen: HotkeyBinding(keyCode: 20, modifiers: [.shift, .command])
        case .copyScreen: HotkeyBinding(keyCode: 20, modifiers: [.control, .shift, .command])
        case .saveArea: HotkeyBinding(keyCode: 21, modifiers: [.shift, .command])
        case .copyArea: HotkeyBinding(keyCode: 21, modifiers: [.control, .shift, .command])
        case .options: HotkeyBinding(keyCode: 23, modifiers: [.shift, .command])
        }
    }
}

/// Reads which of macOS's screenshot shortcuts are active, so MarkShot can warn about clashes.
public enum SystemScreenshotShortcuts {
    /// - Parameter symbolicHotKeys: the `AppleSymbolicHotKeys` preference value, keyed by shortcut ID as a string.
    /// A shortcut with no entry is enabled at its default; a disabled one is omitted.
    public static func enabledBindings(from symbolicHotKeys: [String: Any]?) -> [SystemScreenshotShortcut: HotkeyBinding] {
        var result: [SystemScreenshotShortcut: HotkeyBinding] = [:]
        for shortcut in SystemScreenshotShortcut.allCases {
            guard let entry = symbolicHotKeys?[String(shortcut.rawValue)] as? [String: Any] else {
                result[shortcut] = shortcut.defaultBinding
                continue
            }
            if let enabled = entry["enabled"] as? Bool, !enabled { continue }
            result[shortcut] = binding(from: entry) ?? shortcut.defaultBinding
        }
        return result
    }

    /// The first enabled macOS shortcut (lowest ID) that uses `binding`, if any.
    public static func conflict(
        for binding: HotkeyBinding,
        in enabled: [SystemScreenshotShortcut: HotkeyBinding]
    ) -> SystemScreenshotShortcut? {
        enabled.filter { $0.value == binding }.keys.min { $0.rawValue < $1.rawValue }
    }

    /// `value.parameters` is `[ascii, keyCode, rawFlags]`.
    private static func binding(from entry: [String: Any]) -> HotkeyBinding? {
        guard let value = entry["value"] as? [String: Any],
              let parameters = value["parameters"] as? [Int],
              parameters.count >= 3,
              parameters[1] >= 0, parameters[1] <= Int(UInt16.max),
              parameters[2] >= 0,
              let modifiers = KeyModifiers(raw: RawModifierFlags(rawValue: UInt(parameters[2])))
        else { return nil }
        return HotkeyBinding(keyCode: UInt16(parameters[1]), modifiers: modifiers)
    }
}
