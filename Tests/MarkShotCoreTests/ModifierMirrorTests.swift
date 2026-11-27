import Testing
@testable import MarkShotCore

@Suite struct ModifierMirrorTests {
    /// Every combination of the four chord modifiers, the empty set included.
    private static let allCombinations: [KeyModifiers] = (0..<16).map { bits in
        var modifiers: KeyModifiers = []
        for (i, modifier) in [KeyModifiers.command, .shift, .option, .control].enumerated() where bits & (1 << i) != 0 {
            modifiers.insert(modifier)
        }
        return modifiers
    }

    @Test func modifierMirrorDropsLocks() {
        let raw: RawModifierFlags = [.command, .capsLock, .numericPad, .function]
        #expect(KeyModifiers(raw: raw) == [.command])
        #expect(KeyModifiers(raw: [.capsLock]) == [])
        #expect(KeyModifiers(raw: [.shift, .option, .control, .function]) == [.shift, .option, .control])
    }

    @Test func helpRejects() {
        #expect(KeyModifiers(raw: [.command, .help]) == nil)
        #expect(KeyModifiers(raw: [.help]) == nil)
        // Any bit outside the known device-independent flags is refused too.
        #expect(KeyModifiers(raw: RawModifierFlags(rawValue: RawModifierFlags.command.rawValue | 1 << 24)) == nil)
        #expect(KeyModifiers(raw: RawModifierFlags(rawValue: RawModifierFlags.command.rawValue | 1 << 3)) == nil)
    }

    @Test func rawRoundTrip() {
        for modifiers in Self.allCombinations {
            #expect(KeyModifiers(raw: modifiers.raw) == modifiers, "\(modifiers.rawValue)")
        }
        #expect(KeyModifiers.command.raw == .command)
        #expect(KeyModifiers([.command, .shift, .option, .control]).raw == [.command, .shift, .option, .control])
    }

    /// The values of AppKit's `NSEvent.ModifierFlags`, which the app maps through `rawValue` 1:1.
    @Test func bitValuesMatchAppKit() {
        #expect(RawModifierFlags.capsLock.rawValue == 1 << 16)
        #expect(RawModifierFlags.shift.rawValue == 1 << 17)
        #expect(RawModifierFlags.control.rawValue == 1 << 18)
        #expect(RawModifierFlags.option.rawValue == 1 << 19)
        #expect(RawModifierFlags.command.rawValue == 1 << 20)
        #expect(RawModifierFlags.numericPad.rawValue == 1 << 21)
        #expect(RawModifierFlags.help.rawValue == 1 << 22)
        #expect(RawModifierFlags.function.rawValue == 1 << 23)
    }
}
