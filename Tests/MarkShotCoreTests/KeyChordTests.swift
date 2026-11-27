import Testing
@testable import MarkShotCore

@Suite struct KeyChordTests {
    // The editor's zoom-in pair: "+" and "=" share a key, and "+" needs Shift on some layouts.
    private let zoomIn = [
        KeyChord(key: "+", modifiers: .command, ignoresShift: true),
        KeyChord(key: "=", modifiers: .command, ignoresShift: true),
    ]

    private func zoomInMatches(_ characters: String, _ modifiers: KeyModifiers) -> Bool {
        zoomIn.contains { $0.matches(characters: characters, modifiers: modifiers) }
    }

    @Test func commandEqualsIgnoringShiftMatchesEqualsAndPlus() {
        let equals = KeyChord(key: "=", modifiers: .command, ignoresShift: true)
        #expect(equals.matches(characters: "=", modifiers: .command))
        #expect(equals.matches(characters: "=", modifiers: [.command, .shift]))
        #expect(zoomInMatches("=", .command))
        #expect(zoomInMatches("+", .command))
        #expect(zoomInMatches("+", [.command, .shift]))
        // Shift is ignored, nothing else is.
        #expect(!zoomInMatches("+", [.command, .option]))
        #expect(!zoomInMatches("=", []))
    }

    @Test func optionCommandCIsNotCommandC() {
        let copy = KeyChord(key: "c", modifiers: .command)
        let copyOneX = KeyChord(key: "c", modifiers: [.command, .option])
        #expect(copy.matches(characters: "c", modifiers: .command))
        #expect(!copy.matches(characters: "c", modifiers: [.command, .option]))
        #expect(copyOneX.matches(characters: "c", modifiers: [.command, .option]))
        #expect(!copyOneX.matches(characters: "c", modifiers: .command))
    }

    @Test func shiftCommandZMatchesUppercaseCharacters() {
        let redo = KeyChord(key: "z", modifiers: [.command, .shift])
        #expect(redo.matches(characters: "Z", modifiers: [.command, .shift]))
        #expect(redo.matches(characters: "z", modifiers: [.command, .shift]))
    }

    @Test func commandZIsNotShiftCommandZ() {
        let undo = KeyChord(key: "z", modifiers: .command)
        let redo = KeyChord(key: "z", modifiers: [.command, .shift])
        #expect(!undo.matches(characters: "Z", modifiers: [.command, .shift]))
        #expect(!redo.matches(characters: "z", modifiers: .command))
        #expect(undo.matches(characters: "z", modifiers: .command))
    }

    @Test func otherKeysAndMissingCharactersDoNotMatch() {
        let save = KeyChord(key: "s", modifiers: .command)
        #expect(!save.matches(characters: "a", modifiers: .command))
        #expect(!save.matches(characters: nil, modifiers: .command))
        #expect(!save.matches(characters: "s", modifiers: [.command, .control]))
    }
}
