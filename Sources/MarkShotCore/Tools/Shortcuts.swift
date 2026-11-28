/// A command reachable by a keyboard shortcut, in the main menu, the editor window, or both.
public enum ShortcutCommand: String, CaseIterable, Sendable {
    case settings, closeAllWindows, quit, open, close, deleteScreenshot, save
    case undo, redo, cut, copy, copyOneX, paste, selectAll
    case zoomIn, zoomOut, zoomToFit
}

/// One key chord bound to a command.
public struct Shortcut: Equatable, Sendable {
    public let command: ShortcutCommand
    public let chord: KeyChord
    /// Whether the main menu shows this chord as the command's key equivalent. False for an extra chord that
    /// only the editor window handles (⌘= beside ⌘+), so the menu shows each command once.
    public let isMenuEquivalent: Bool

    public init(_ command: ShortcutCommand, _ chord: KeyChord, isMenuEquivalent: Bool = true) {
        self.command = command
        self.chord = chord
        self.isMenuEquivalent = isMenuEquivalent
    }
}

/// The app's single shortcut table. The main menu takes its key equivalents from it and the editor window
/// matches key presses against it; what each command does lives in the app (`EditorWindowController.shortcutAction(for:)`).
public enum Shortcuts {
    /// The ⌫ (Delete) key as a key press reports it.
    public static let deleteKey = "\u{7F}"

    public static let all: [Shortcut] = [
        Shortcut(.settings, KeyChord(key: ",", modifiers: .command)),
        // MarkShot lives in the menu bar: ⌘Q closes its windows and keeps it running; ⌥⌘Q really quits.
        Shortcut(.closeAllWindows, KeyChord(key: "q", modifiers: .command)),
        Shortcut(.quit, KeyChord(key: "q", modifiers: [.command, .option])),
        Shortcut(.open, KeyChord(key: "o", modifiers: .command)),
        Shortcut(.close, KeyChord(key: "w", modifiers: .command)),
        // ⌫ arrives as DEL ("\u{7F}") in `charactersIgnoringModifiers`; the menu shows it as ⌫.
        Shortcut(.deleteScreenshot, KeyChord(key: Shortcuts.deleteKey, modifiers: .command)),
        Shortcut(.save, KeyChord(key: "s", modifiers: .command)),
        Shortcut(.undo, KeyChord(key: "z", modifiers: .command)),
        Shortcut(.redo, KeyChord(key: "z", modifiers: [.command, .shift])),
        Shortcut(.cut, KeyChord(key: "x", modifiers: .command)),
        Shortcut(.copy, KeyChord(key: "c", modifiers: .command)),
        Shortcut(.copyOneX, KeyChord(key: "c", modifiers: [.command, .option])),
        Shortcut(.paste, KeyChord(key: "v", modifiers: .command)),
        Shortcut(.selectAll, KeyChord(key: "a", modifiers: .command)),
        // "+" and "=" share a key, and "+" needs Shift on some layouts: Shift is ignored for both.
        Shortcut(.zoomIn, KeyChord(key: "+", modifiers: .command, ignoresShift: true)),
        Shortcut(.zoomIn, KeyChord(key: "=", modifiers: .command, ignoresShift: true), isMenuEquivalent: false),
        Shortcut(.zoomOut, KeyChord(key: "-", modifiers: .command, ignoresShift: true)),
        Shortcut(.zoomToFit, KeyChord(key: "0", modifiers: .command)),
    ]

    /// Every chord bound to `command`, in table order.
    public static func chords(for command: ShortcutCommand) -> [KeyChord] {
        all.filter { $0.command == command }.map(\.chord)
    }

    /// The chord the main menu shows for `command`, if any.
    public static func menuChord(for command: ShortcutCommand) -> KeyChord? {
        all.first { $0.command == command && $0.isMenuEquivalent }?.chord
    }

    /// The command whose chord matches a key press (`characters` ignoring modifiers, exact `modifiers`).
    public static func command(matching characters: String?, modifiers: KeyModifiers) -> ShortcutCommand? {
        all.first { $0.chord.matches(characters: characters, modifiers: modifiers) }?.command
    }
}
