/// A plain mirror of AppKit's device-independent modifier flags (`NSEvent.ModifierFlags`), with the same bit
/// values, so the conversions to and from `KeyModifiers` live in core and are tested there. The app maps it
/// 1:1 through `rawValue`, in both directions.
public struct RawModifierFlags: OptionSet, Sendable {
    public let rawValue: UInt
    public init(rawValue: UInt) { self.rawValue = rawValue }

    public static let capsLock = RawModifierFlags(rawValue: 1 << 16)
    public static let shift = RawModifierFlags(rawValue: 1 << 17)
    public static let control = RawModifierFlags(rawValue: 1 << 18)
    public static let option = RawModifierFlags(rawValue: 1 << 19)
    public static let command = RawModifierFlags(rawValue: 1 << 20)
    public static let numericPad = RawModifierFlags(rawValue: 1 << 21)
    public static let help = RawModifierFlags(rawValue: 1 << 22)
    public static let function = RawModifierFlags(rawValue: 1 << 23)
}

extension KeyModifiers {
    private static let mirrored: [(RawModifierFlags, KeyModifiers)] = [
        (.command, .command), (.shift, .shift), (.option, .option), (.control, .control),
    ]

    /// A key event's modifiers, ignoring Caps Lock, numeric-pad and function-key flags. Nil when any other
    /// flag is held (Help, or a bit this mirror doesn't know): no chord matches then.
    public init?(raw: RawModifierFlags) {
        var rest = raw.subtracting([.capsLock, .numericPad, .function])
        var result: KeyModifiers = []
        for (flag, modifier) in Self.mirrored where rest.contains(flag) {
            result.insert(modifier)
            rest.remove(flag)
        }
        guard rest.isEmpty else { return nil }
        self = result
    }

    /// These modifiers as raw flags, e.g. for a menu item's key-equivalent mask.
    public var raw: RawModifierFlags {
        var raw: RawModifierFlags = []
        for (flag, modifier) in Self.mirrored where contains(modifier) { raw.insert(flag) }
        return raw
    }
}
