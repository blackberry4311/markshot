import AppKit
import Carbon.HIToolbox
import UniformTypeIdentifiers
import MarkShotCore

/// Owns the capture flow, the open editors and the global hotkey for the app's lifetime.
@MainActor
final class AppCoordinator: NSObject {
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
                try openEditor(url: url, fallbackScale: fallbackScale, captureURL: url)
            } catch {
                showError(error, otherwise: Self.captureFailedTitle)
            }
        }
    }

    @objc func openImage() {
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

    func editorDidClose(_ c: EditorWindowController) {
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

    /// Minimal main menu; every item is nil-targeted, so it goes to whatever has keyboard focus (a text
    /// field such as the Save panel's name field handles Cut / Copy / Paste / Select All itself; on the
    /// canvas, Copy reaches `EditorWindowController.copy(_:)` and Cut / Paste / Select All are disabled).
    /// While the canvas or the inline text editor has focus, the editor window handles its shortcuts
    /// before this menu sees them (`EditorWindowController.handleKeyEquivalent`).
    private func makeMainMenu() -> NSMenu {
        let main = NSMenu()

        let app = NSMenu(title: "MarkShot")
        app.addItem(withTitle: "Quit MarkShot", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        add(app, to: main)

        let file = NSMenu(title: "File")
        file.addItem(withTitle: "Open Image…", action: #selector(openImage), keyEquivalent: "o").target = self
        file.addItem(withTitle: "Close", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
        file.addItem(withTitle: "Save…", action: #selector(EditorWindowController.saveDocument(_:)), keyEquivalent: "s")
        add(file, to: main)

        let edit = NSMenu(title: "Edit")
        edit.addItem(withTitle: "Undo", action: Selector(("undo:")), keyEquivalent: "z")
        edit.addItem(withTitle: "Redo", action: Selector(("redo:")), keyEquivalent: "Z")
        edit.addItem(.separator())
        edit.addItem(withTitle: "Cut", action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        edit.addItem(withTitle: "Copy", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        edit.addItem(withTitle: "Copy 1×", action: #selector(EditorWindowController.copyOneX(_:)), keyEquivalent: "c")
            .keyEquivalentModifierMask = [.command, .option]
        edit.addItem(withTitle: "Paste", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        edit.addItem(withTitle: "Delete", action: #selector(NSText.delete(_:)), keyEquivalent: "")
        edit.addItem(withTitle: "Select All", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        add(edit, to: main)

        let view = NSMenu(title: "View")
        view.addItem(withTitle: "Zoom In", action: #selector(EditorWindowController.zoomIn(_:)), keyEquivalent: "+")
        view.addItem(withTitle: "Zoom Out", action: #selector(EditorWindowController.zoomOut(_:)), keyEquivalent: "-")
        view.addItem(withTitle: "Zoom to Fit", action: #selector(EditorWindowController.zoomToFit(_:)),
                     keyEquivalent: "0")
        add(view, to: main)

        return main
    }

    private func add(_ submenu: NSMenu, to main: NSMenu) {
        let item = NSMenuItem(title: submenu.title, action: nil, keyEquivalent: "")
        item.submenu = submenu
        main.addItem(item)
    }
}
