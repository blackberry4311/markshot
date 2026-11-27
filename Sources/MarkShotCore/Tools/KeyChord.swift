/// Modifier keys of a key chord, independent of AppKit.
public struct KeyModifiers: OptionSet, Sendable, Hashable {
    public let rawValue: Int
    public init(rawValue: Int) { self.rawValue = rawValue }

    public static let command = KeyModifiers(rawValue: 1 << 0)
    public static let shift = KeyModifiers(rawValue: 1 << 1)
    public static let option = KeyModifiers(rawValue: 1 << 2)
    public static let control = KeyModifiers(rawValue: 1 << 3)
}

/// A keyboard shortcut: a key (as typed, lowercased) and the exact modifiers held with it.
public struct KeyChord: Equatable, Sendable {
    public let key: String
    public let modifiers: KeyModifiers
    /// For symbols such as "+" that need Shift on some layouts: Shift is then neither required nor refused.
    public let ignoresShift: Bool

    public init(key: String, modifiers: KeyModifiers, ignoresShift: Bool = false) {
        self.key = key
        self.modifiers = modifiers
        self.ignoresShift = ignoresShift
    }

    /// Whether a key press matches: `characters` (the key ignoring modifiers) lowercased equals `key`, and the
    /// held `modifiers` equal the chord's exactly (Shift dropped from both sides when `ignoresShift`).
    public func matches(characters: String?, modifiers held: KeyModifiers) -> Bool {
        guard characters?.lowercased() == key else { return false }
        var held = held
        var wanted = modifiers
        if ignoresShift {
            held.remove(.shift)
            wanted.remove(.shift)
        }
        return held == wanted
    }
}
