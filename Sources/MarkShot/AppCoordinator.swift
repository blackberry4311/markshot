import AppKit
import Carbon.HIToolbox
import UniformTypeIdentifiers
import MarkShotCore

/// Owns the capture flow, the open editors and the global hotkey for the app's lifetime.
@MainActor
final class AppCoordinator: NSObject, OpenImageResponder {
    static let shared = AppCoordinator()

    private let capturer = ScreenCapturer()
    /// The open editor windows, in opening order.
    private(set) var editors: [EditorWindowController] = []
    private var hotkey: GlobalHotkey?
    private var isCapturing = false

    private override init() {
        super.init()
        hotkey = GlobalHotkey(keyCode: UInt32(kVK_ANSI_4), modifiers: UInt32(controlKey | shiftKey)) { [weak self] in
            self?.capture(.region)
        }
    }

    // MARK: - Capture and open

    func capture(_ mode: CaptureMode) {
        guard !isCapturing, ScreenRecordingPermission.ensure() else { return }
        isCapturing = true
        Task {
            defer { isCapturing = false }
            do {
                guard let url = try await capturer.capture(mode) else { return }  // cancelled
                let fallbackScale = NSScreen.main?.backingScaleFactor ?? 2
                do {
                    try openEditor(url: url, fallbackScale: fallbackScale, captureURL: url)
                } catch {
                    // No editor owns the file, so nothing else would delete it before the next launch.
                    // Only a capture's own temp file is deleted, never anything else.
                    if TempCaptures.isCapture(url) { try? FileManager.default.removeItem(at: url) }
                    throw error
                }
            } catch {
                showError(error, otherwise: Self.captureFailedTitle)
            }
        }
    }

    /// File ▸ Open Image… (and ⌘O). The menu item targets the coordinator explicitly (see `menuItem`), so it does
    /// not depend on the SwiftUI-owned app delegate forwarding the action.
    @objc func openImage(_ sender: Any?) { openImage() }

    func openImage() {
        NSApp.activate()
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.image]
        panel.allowsMultipleSelection = false
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            try openEditor(url: url, fallbackScale: 1, captureURL: nil)
        } catch {
            showError(error, otherwise: Self.openFailedTitle)
        }
    }

    private func openEditor(url: URL, fallbackScale: CGFloat, captureURL: URL?) throws {
        let loaded = try ImageLoader.load(url, fallbackScale: fallbackScale)
        let state = EditorState(document: MarkupDocument(image: loaded.image, scale: loaded.scale))
        let editor = EditorWindowController(state: state)
        editor.captureURL = captureURL
        editor.onClose = { [weak self] in self?.editorDidClose($0) }
        if captureURL == nil { editor.window?.title = url.lastPathComponent }

        if editors.isEmpty {
            NSApp.setActivationPolicy(.regular)
            NSApp.mainMenu = makeMainMenu()
        }
        editors.append(editor)
        NSApp.activate()
        editor.showWindow(nil)
        editor.window?.makeKeyAndOrderFront(nil)
    }

    private func editorDidClose(_ c: EditorWindowController) {
        editors.removeAll { $0 === c }
        if editors.isEmpty { NSApp.setActivationPolicy(.accessory) }
    }

    private static let openFailedTitle = "Couldn’t open the image"
    private static let captureFailedTitle = "Couldn’t capture the screen"

    /// The title names what failed: reading the image (a captured or an opened file) or the capture itself;
    /// any other error gets `otherwise`, the title for the flow it came from.
    private func showError(_ error: Error, otherwise fallbackTitle: String) {
        NSApp.activate()
        let alert = NSAlert()
        alert.alertStyle = .warning
        switch error {
        case is ImageLoadError: alert.messageText = Self.openFailedTitle
        case is CaptureError: alert.messageText = Self.captureFailedTitle
        default: alert.messageText = fallbackTitle
        }
        switch error {
        case CaptureError.failed(let code):
            alert.informativeText = "screencapture exited with code \(code)."
        case ImageLoadError.unreadable(let url):
            alert.informativeText = "“\(url.lastPathComponent)” isn’t a readable image."
        default:
            alert.informativeText = error.localizedDescription
        }
        alert.runModal()
    }

    // MARK: - Main menu (shown only while the app is .regular)

    /// Minimal main menu; every item is nil-targeted, so it goes to whatever has keyboard focus (a text field
    /// such as the Save panel's name field handles Cut / Copy / Paste / Select All itself; on the canvas, Copy
    /// reaches `EditorWindowController.copy(_:)` and Cut / Paste / Select All are disabled). Open Image… is
    /// handled by no window and reaches the app delegate at the end of the responder chain.
    /// Titles, actions and key equivalents come from the shortcut table (`Shortcuts.all` for the chords,
    /// `EditorWindowController.shortcutAction(for:)` for the rest). While the canvas or the inline text editor
    /// has focus, the editor window handles the same chords before this menu sees them
    /// (`EditorWindowController.handleKeyEquivalent`).
    private func makeMainMenu() -> NSMenu {
        let main = NSMenu()

        add(menu("MarkShot", [.quit]), to: main)

        let file = menu("File", [.open, .close, .save])
        add(file, to: main)

        let edit = menu("Edit", [.undo, .redo])
        edit.addItem(.separator())
        for command: ShortcutCommand in [.cut, .copy, .copyOneX, .paste] { edit.addItem(menuItem(command)) }
        edit.addItem(withTitle: "Delete", action: #selector(NSText.delete(_:)), keyEquivalent: "")
        edit.addItem(menuItem(.selectAll))
        add(edit, to: main)

        add(menu("View", [.zoomIn, .zoomOut, .zoomToFit]), to: main)

        return main
    }

    private func menu(_ title: String, _ commands: [ShortcutCommand]) -> NSMenu {
        let menu = NSMenu(title: title)
        for command in commands { menu.addItem(menuItem(command)) }
        return menu
    }

    /// A menu item for a table command, its key equivalent built from the command's menu chord. ⌘= (Zoom In's
    /// second chord) is not shown: the editor window handles it (`isMenuEquivalent` is false).
    private func menuItem(_ command: ShortcutCommand) -> NSMenuItem {
        let action = EditorWindowController.shortcutAction(for: command)
        let item = NSMenuItem(title: action.menuTitle, action: action.selector, keyEquivalent: "")
        if let chord = Shortcuts.menuChord(for: command) {
            item.keyEquivalent = chord.key
            item.keyEquivalentModifierMask = NSEvent.ModifierFlags(chord.modifiers)
        }
        // Open Image… is the one item no editor handles, so it is not left to the responder chain.
        if command == .open { item.target = self }
        return item
    }

    private func add(_ submenu: NSMenu, to main: NSMenu) {
        let item = NSMenuItem(title: submenu.title, action: nil, keyEquivalent: "")
        item.submenu = submenu
        main.addItem(item)
    }
}
