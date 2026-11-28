import Testing
@testable import MarkShotCore

@Suite struct ShortcutsTests {
    /// The key presses a chord accepts: its own modifiers, and with Shift added too when Shift is ignored.
    private func presses(of chord: KeyChord) -> [(String, KeyModifiers)] {
        var presses = [(chord.key, chord.modifiers)]
        if chord.ignoresShift { presses.append((chord.key, chord.modifiers.union(.shift))) }
        return presses
    }

    @Test func noTwoShortcutsShareAKeyPress() {
        for (i, shortcut) in Shortcuts.all.enumerated() {
            for (key, modifiers) in presses(of: shortcut.chord) {
                let matching = Shortcuts.all.indices.filter {
                    Shortcuts.all[$0].chord.matches(characters: key, modifiers: modifiers)
                }
                #expect(matching == [i], "\(shortcut.command) press \(key) is also bound elsewhere")
            }
        }
    }

    @Test func zoomInHasThePlusAndEqualsPairWithPlusInTheMenu() {
        let plus = KeyChord(key: "+", modifiers: .command, ignoresShift: true)
        let equals = KeyChord(key: "=", modifiers: .command, ignoresShift: true)
        #expect(Shortcuts.chords(for: .zoomIn) == [plus, equals])
        #expect(Shortcuts.menuChord(for: .zoomIn) == plus)
        #expect(Shortcuts.command(matching: "=", modifiers: .command) == .zoomIn)
        #expect(Shortcuts.command(matching: "+", modifiers: [.command, .shift]) == .zoomIn)
    }

    @Test func everyCommandHasExactlyOneMenuChord() {
        for command in ShortcutCommand.allCases {
            #expect(Shortcuts.all.filter { $0.command == command && $0.isMenuEquivalent }.count == 1,
                    "\(command)")
        }
    }

    @Test func pressesResolveToTheirCommands() {
        #expect(Shortcuts.command(matching: "c", modifiers: .command) == .copy)
        #expect(Shortcuts.command(matching: "c", modifiers: [.command, .option]) == .copyOneX)
        #expect(Shortcuts.command(matching: "z", modifiers: .command) == .undo)
        #expect(Shortcuts.command(matching: "Z", modifiers: [.command, .shift]) == .redo)
        #expect(Shortcuts.command(matching: "-", modifiers: .command) == .zoomOut)
        #expect(Shortcuts.command(matching: "0", modifiers: .command) == .zoomToFit)
        #expect(Shortcuts.command(matching: "w", modifiers: .command) == .close)
        #expect(Shortcuts.command(matching: "s", modifiers: .command) == .save)
        #expect(Shortcuts.command(matching: "x", modifiers: .command) == .cut)
        #expect(Shortcuts.command(matching: "v", modifiers: .command) == .paste)
        #expect(Shortcuts.command(matching: "a", modifiers: .command) == .selectAll)
        #expect(Shortcuts.command(matching: "o", modifiers: .command) == .open)
        #expect(Shortcuts.command(matching: "q", modifiers: .command) == .closeAllWindows)
        #expect(Shortcuts.command(matching: "q", modifiers: [.command, .option]) == .quit)
        #expect(Shortcuts.command(matching: "s", modifiers: [.command, .control]) == nil)
        #expect(Shortcuts.command(matching: nil, modifiers: .command) == nil)
        #expect(Shortcuts.command(matching: "\u{7F}", modifiers: .command) == .deleteScreenshot)
        #expect(Shortcuts.command(matching: "\u{7F}", modifiers: []) == nil)
    }

    @Test func settingsIsCommandComma() {
        #expect(Shortcuts.menuChord(for: .settings) == KeyChord(key: ",", modifiers: .command))
        #expect(Shortcuts.command(matching: ",", modifiers: .command) == .settings)
    }

    @Test func commandQClosesWindowsAndOptionCommandQQuits() {
        #expect(Shortcuts.menuChord(for: .closeAllWindows) == KeyChord(key: "q", modifiers: .command))
        #expect(Shortcuts.menuChord(for: .quit) == KeyChord(key: "q", modifiers: [.command, .option]))
        #expect(Shortcuts.command(matching: "q", modifiers: [.command, .shift]) == nil)
    }
}
