extension KeyModifiers: Codable {
    public init(from decoder: Decoder) throws {
        self.init(rawValue: try decoder.singleValueContainer().decode(Int.self))
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(rawValue)
    }
}

/// A global shortcut: a virtual key code and the modifiers held with it.
public struct HotkeyBinding: Codable, Hashable, Sendable {
    public let keyCode: UInt16
    public let modifiers: KeyModifiers

    public init(keyCode: UInt16, modifiers: KeyModifiers) {
        self.keyCode = keyCode
        self.modifiers = modifiers
    }

    /// Global shortcuts need Command, Control or Option; Shift alone would hijack ordinary typing.
    public var isValid: Bool {
        !modifiers.isDisjoint(with: [.command, .control, .option])
    }

    /// Carbon modifier mask (cmdKey, shiftKey, optionKey, controlKey), spelled out so core need not import Carbon.
    public var carbonModifiers: UInt32 {
        var mask: UInt32 = 0
        if modifiers.contains(.command) { mask |= 0x0100 }
        if modifiers.contains(.shift) { mask |= 0x0200 }
        if modifiers.contains(.option) { mask |= 0x0800 }
        if modifiers.contains(.control) { mask |= 0x1000 }
        return mask
    }

    /// Modifier glyphs in the standard macOS order: ⌃⌥⇧⌘.
    public var modifierSymbols: String {
        var symbols = ""
        if modifiers.contains(.control) { symbols += "⌃" }
        if modifiers.contains(.option) { symbols += "⌥" }
        if modifiers.contains(.shift) { symbols += "⇧" }
        if modifiers.contains(.command) { symbols += "⌘" }
        return symbols
    }

    /// MarkShot's own default for region capture: ⌃⇧4.
    public static let regionDefault = HotkeyBinding(keyCode: 21, modifiers: [.control, .shift])
    /// macOS's built-in region screenshot shortcut: ⇧⌘4.
    public static let macOSRegion = HotkeyBinding(keyCode: 21, modifiers: [.command, .shift])
    /// macOS's built-in full-screen screenshot shortcut: ⇧⌘3.
    public static let macOSFullScreen = HotkeyBinding(keyCode: 20, modifiers: [.command, .shift])
}
