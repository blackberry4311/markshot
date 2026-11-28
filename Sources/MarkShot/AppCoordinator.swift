import AppKit
import UniformTypeIdentifiers
import MarkShotCore

/// Owns the capture flow and the open editors for the app's lifetime.
@MainActor
final class AppCoordinator: NSObject, OpenImageResponder, SettingsResponder, CloseAllWindowsResponder {
    static let shared = AppCoordinator()

    private let capturer = ScreenCapturer()
    /// The open editor windows, in opening order.
    private(set) var editors: [EditorWindowController] = []
    private var isCapturing = false

    private override init() {
        super.init()
        // Creating the settings registers the saved capture shortcuts; its controller calls `capture(_:)`.
        _ = AppSettings.shared
    }

    // MARK: - Capture and open

    func capture(_ mode: CaptureMode) {
        guard !isCapturing, ScreenRecordingPermission.ensure() else { return }
        isCapturing = true
        // Full Screen captures the display under the mouse when the capture starts, and its thumbnail shows there.
        let startScreen = NSScreen.underMouse
        let display = mode == .fullScreen ? Self.screencaptureIndex(of: startScreen) : nil
        Task {
            defer { isCapturing = false }
            do {
                let fallbackScale = NSScreen.main?.backingScaleFactor ?? 2
                // CaptureLoader deletes the file itself if it can't be loaded.
                guard let capture = try await CaptureLoader.captureAndLoad(
                    mode, display: display, capturer: capturer, fallbackScale: fallbackScale) else { return }  // cancelled
                if SettingsKeys.showsFloatingThumbnail {
                    // The thumbnail owns the temporary file until it is opened, saved or discarded.
                    ThumbnailController.shared.show(image: capture.image, scale: capture.scale,
                                                    captureURL: capture.url, capturedAt: capture.capturedAt,
                                                    screen: mode == .fullScreen ? startScreen : NSScreen.underMouse)
                } else {
                    openEditor(image: capture.image, scale: capture.scale, title: nil, captureURL: capture.url,
                               createdAt: capture.capturedAt)
                }
            } catch {
                showError(error, otherwise: Self.captureFailedTitle)
            }
        }
    }

    /// The `screencapture -D` number of `screen`, or nil (main display) if it can't be found. Displays that
    /// mirror another are left out of the list: they aren't screens of their own (`NSScreen` skips them too).
    private static func screencaptureIndex(of screen: NSScreen?) -> Int? {
        guard let id = screen?.displayID else { return nil }
        var count: UInt32 = 0
        guard CGGetActiveDisplayList(0, nil, &count) == .success, count > 0 else { return nil }
        var ids = [CGDirectDisplayID](repeating: 0, count: Int(count))
        guard CGGetActiveDisplayList(count, &ids, &count) == .success else { return nil }
        let screens = ids.prefix(Int(count)).filter { CGDisplayMirrorsDisplay($0) == kCGNullDirectDisplay }
        return ScreencaptureDisplay.index(of: id, activeDisplays: Array(screens))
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
            let loaded = try ImageLoader.load(url, fallbackScale: 1)
            openEditor(image: loaded.image, scale: loaded.scale, title: url.lastPathComponent, captureURL: nil,
                       createdAt: Date())
        } catch {
            showError(error, otherwise: Self.openFailedTitle)
        }
    }

    /// Opens and activates an editor. `captureURL` is a capture's temporary file, which the editor then owns
    /// (nil for Open Image…); `createdAt` is the moment of the shot (`CaptureLoader.captureTime`) or the open time.
    @discardableResult
    func openEditor(image: CGImage, scale: CGFloat, title: String?, captureURL: URL?,
                    createdAt: Date) -> EditorWindowController {
        let state = EditorState(document: MarkupDocument(image: image, scale: scale))
        let editor = EditorWindowController(state: state, isCapture: captureURL != nil, createdAt: createdAt)
        editor.captureURL = captureURL
        editor.onClose = { [weak self] in self?.editorDidClose($0) }
        if let title { editor.window?.title = title }

        editors.append(editor)
        updateActivationPolicy()
        NSApp.activate()
        editor.showWindow(nil)
        editor.window?.makeKeyAndOrderFront(nil)
        return editor
    }

    private func editorDidClose(_ c: EditorWindowController) {
        editors.removeAll { $0 === c }
        updateActivationPolicy()
    }

    /// Settings… (⌘,) in the main menu; the item targets the coordinator explicitly (see `menuItem`).
    @objc func showSettings(_ sender: Any?) { SettingsWindowController.shared.show() }

    /// Close All Windows (⌘Q): closes Settings and asks every editor to close through its normal close gate
    /// (the unsaved-changes sheet, or auto-save when that's on). An editor whose sheet the user cancels stays
    /// open. MarkShot keeps running in the menu bar; Quit MarkShot (⌥⌘Q, or the menu bar icon) really quits.
    @objc func closeAllWindows(_ sender: Any?) {
        SettingsWindowController.shared.close()
        for editor in editors { editor.window?.performClose(nil) }
    }

    // MARK: - Activation policy

    /// The one place that decides the activation policy: `.regular` (Dock icon, main menu, can take focus)
    /// while any editor or the Settings window is open, `.accessory` (menu bar only) otherwise. Call it after
    /// an editor or Settings opens or closes.
    func updateActivationPolicy() {
        let wanted: NSApplication.ActivationPolicy =
            editors.isEmpty && !SettingsWindowController.shared.isOpen ? .accessory : .regular
        guard NSApp.activationPolicy() != wanted else { return }
        NSApp.setActivationPolicy(wanted)
        if wanted == .regular { NSApp.mainMenu = makeMainMenu() }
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

    // MARK: - Main menu (shown only while the app is .regular: an editor or Settings is open)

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

        let app = menu("MarkShot", [.settings])
        app.addItem(.separator())
        app.addItem(menuItem(.closeAllWindows))
        app.addItem(menuItem(.quit))
        add(app, to: main)

        let file = menu("File", [.open, .close, .deleteScreenshot, .save])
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
            // A menu shows ⌫ for the backspace character, not for the DEL a key press reports.
            item.keyEquivalent = chord.key == Shortcuts.deleteKey ? "\u{8}" : chord.key
            item.keyEquivalentModifierMask = NSEvent.ModifierFlags(chord.modifiers)
        }
        // Open Image…, Settings… and Close All Windows are handled by no window, so they are not left to the
        // responder chain.
        if command == .open || command == .settings || command == .closeAllWindows { item.target = self }
        return item
    }

    private func add(_ submenu: NSMenu, to main: NSMenu) {
        let item = NSMenuItem(title: submenu.title, action: nil, keyEquivalent: "")
        item.submenu = submenu
        main.addItem(item)
    }
}
