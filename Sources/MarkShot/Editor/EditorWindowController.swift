import AppKit
import SwiftUI
import UniformTypeIdentifiers
import MarkShotCore

/// One editor window per image: the SwiftUI toolbar above a scroll view whose document view is the canvas.
@MainActor
final class EditorWindowController: NSWindowController, NSWindowDelegate, @preconcurrency NSSharingServicePickerDelegate {
    private static let zoomStep: CGFloat = 1.25
    private static let minContentSize = NSSize(width: 320, height: 200)

    let state: EditorState
    /// The temporary capture file, if this editor came from a capture; deleted on close.
    /// Nil for Open Image, whose file is the user's and is never deleted.
    var captureURL: URL?
    /// Whether this editor came from a capture (rather than Open Image…). Fixed at open time: unlike
    /// `captureURL`, it stays true after the temporary file is deleted.
    let isCapture: Bool
    /// The moment of the shot for a capture (names its saved, shared and dragged files), or when it was opened.
    let createdAt: Date
    /// Called once the window is closing, after the capture file is deleted; the owner forgets the editor.
    var onClose: ((EditorWindowController) -> Void)?

    private let scrollView = NSScrollView()
    private let canvas: CanvasNSView
    private let toolbar: NSHostingView<EditorToolbar>
    private let copiedPill = CopiedPillView()
    /// The share picker while it is showing; released once it closes.
    private var sharePicker: NSSharingServicePicker?
    /// The document's crop when the window was last sized for it; a change means a crop apply, undo or redo.
    private var fittedCrop: CGRect?
    /// The image rect the canvas was last laid out for by `observeVisibleRect`.
    private var laidOutVisibleRect: CGRect

    init(state: EditorState, isCapture: Bool, createdAt: Date) {
        self.state = state
        self.isCapture = isCapture
        self.createdAt = createdAt
        canvas = CanvasNSView(state: state)
        toolbar = NSHostingView(rootView: EditorToolbar(state: state))
        laidOutVisibleRect = state.visibleImageRect

        let window = EditorWindow(contentRect: NSRect(origin: .zero, size: Self.minContentSize),
                                  styleMask: [.titled, .closable, .miniaturizable, .resizable],
                                  backing: .buffered, defer: false)
        window.title = "MarkShot"
        window.isReleasedWhenClosed = false
        super.init(window: window)
        window.delegate = self
        window.keyEquivalentHandler = { [weak self] event in self?.handleKeyEquivalent(event) ?? false }
        toolbar.rootView = EditorToolbar(state: state,
                                         onCopy: { [weak self] scale in self?.copyImage(scale) },
                                         onSave: { [weak self] in self?.saveImage() },
                                         onShare: { [weak self] view, rect in self?.shareImage(from: view, rect: rect) },
                                         onCustomColor: { [weak self] view in self?.showColorPanel(from: view) },
                                         onDelete: isCapture ? { [weak self] in self?.deleteScreenshot() } : nil,
                                         onAction: { [weak self] in self?.focusEditor() })

        scrollView.hasVerticalScroller = true
        scrollView.hasHorizontalScroller = true
        scrollView.autohidesScrollers = true
        scrollView.borderType = .noBorder
        scrollView.drawsBackground = false
        scrollView.documentView = canvas
        window.contentView = makeContentView()
        window.makeFirstResponder(canvas)

        scrollView.contentView.postsFrameChangedNotifications = true
        NotificationCenter.default.addObserver(self, selector: #selector(clipViewFrameDidChange(_:)),
                                               name: NSView.frameDidChangeNotification,
                                               object: scrollView.contentView)
        fittedCrop = state.document.cropRect
        placeWindow()
        layoutCanvas()
        observeVisibleRect()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    // MARK: - Window

    private func makeContentView() -> NSView {
        let container = NSView()
        for view in [toolbar, scrollView, copiedPill] as [NSView] {
            view.translatesAutoresizingMaskIntoConstraints = false
            container.addSubview(view)
        }
        NSLayoutConstraint.activate([
            toolbar.topAnchor.constraint(equalTo: container.topAnchor),
            toolbar.leadingAnchor.constraint(equalTo: container.leadingAnchor),
            toolbar.trailingAnchor.constraint(equalTo: container.trailingAnchor),
            scrollView.topAnchor.constraint(equalTo: toolbar.bottomAnchor),
            scrollView.leadingAnchor.constraint(equalTo: container.leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: container.trailingAnchor),
            scrollView.bottomAnchor.constraint(equalTo: container.bottomAnchor),
            copiedPill.topAnchor.constraint(equalTo: scrollView.topAnchor, constant: 12),
            copiedPill.centerXAnchor.constraint(equalTo: container.centerXAnchor),
        ])
        return container
    }

    /// Opens the window sized by `fittedContentSize` for the document's visible area, centered on the
    /// screen under the mouse. The window is never narrower than the toolbar.
    private func placeWindow() {
        guard let window, let screen = NSScreen.underMouse else { return }
        let bar = toolbar.fittingSize
        window.contentMinSize = NSSize(width: max(Self.minContentSize.width, bar.width.rounded(.up)),
                                       height: Self.minContentSize.height + bar.height)
        let visible = screen.visibleFrame
        let frameSize = fittedFrameSize(visibleFrame: visible)
        window.setFrame(NSRect(x: (visible.midX - frameSize.width / 2).rounded(),
                               y: (visible.midY - frameSize.height / 2).rounded(),
                               width: frameSize.width, height: frameSize.height), display: false)
    }

    /// After a crop is applied, undone or redone: the same size rule as opening, for the document's new
    /// visible area (the crop, or the whole image), keeping the top-left corner and staying on screen.
    /// In crop mode (undo/redo there) it is sized for what Select will show, so leaving the tool needs no refit.
    private func fitWindowToCrop() {
        guard let window, let screen = window.screen ?? NSScreen.underMouse else { return }
        let visible = screen.visibleFrame
        let frame = WindowFit.frame(keepingTopLeftOf: window.frame, size: fittedFrameSize(visibleFrame: visible),
                                    within: visible)
        if frame != window.frame { window.setFrame(frame, display: true) }
    }

    /// Window frame size for the document's visible area at fit zoom (never above actual size), capped at
    /// 85% of `visibleFrame` with the aspect kept (`WindowFit`), and at least `contentMinSize`.
    private func fittedFrameSize(visibleFrame: NSRect) -> NSSize {
        guard let window else { return .zero }
        let doc = state.document
        let content = WindowFit.contentSize(visible: doc.visibleRect.size, scale: doc.scale,
                                            visibleFrame: visibleFrame.size,
                                            chrome: window.frameRect(forContentRect: .zero).size,
                                            toolbarHeight: toolbar.fittingSize.height,
                                            minContent: window.contentMinSize)
        return window.frameRect(forContentRect: NSRect(origin: .zero, size: content)).size
    }

    func windowWillReturnUndoManager(_ window: NSWindow) -> UndoManager? {
        state.undoManager
    }

    /// The single close gate for every route (⌘W, title-bar button, File ▸ Close): an open text edit is
    /// committed to the document first, so nothing typed is lost.
    /// - Auto-save on (`SettingsKeys.autoSaveOnClose`): saves to the screenshot folder with no prompt
    ///   (`autoSaveIfNeeded`). Saved, or nothing to save → closes. Failed → a sheet says why, the window stays.
    ///   A second close after a save finds the content already saved, so it never writes twice.
    /// - Off: content that differs from what was last copied or saved asks Copy & Close / Discard / Cancel in a
    ///   sheet. The sheet's choice closes with `close()`, which does not consult this method again, so the
    ///   prompt cannot re-enter.
    func windowShouldClose(_ sender: NSWindow) -> Bool {
        // Never close underneath an attached sheet (the Save panel or this close prompt).
        guard sender.attachedSheet == nil else { return false }
        if SettingsKeys.autoSavesOnClose {
            switch autoSaveIfNeeded() {
            case .success:
                return true
            case .failure(let error):
                showSaveFailed(error)
                return false
            }
        }
        canvas.commitTextEdit()
        guard state.hasUnsavedWork else { return true }

        let alert = NSAlert()
        alert.messageText = "Copy your changes before closing?"
        alert.informativeText = "They haven’t been copied or saved since your last change."
        alert.addButton(withTitle: "Copy & Close")
        alert.addButton(withTitle: "Discard").hasDestructiveAction = true
        alert.addButton(withTitle: "Cancel")
        alert.beginSheetModal(for: sender) { [weak self] response in
            guard let self else { return }
            switch response {
            case .alertFirstButtonReturn:
                // Close only once the copy succeeded, so a failed copy never loses the work.
                if self.copyImage(.full) { self.window?.close() }
            case .alertSecondButtonReturn:
                self.window?.close()
            default:
                break
            }
        }
        return false
    }

    /// A drag whose mouse-up went to another app (⌘-Tab, a notification, a sheet) would otherwise stay
    /// in progress and block undo; cancel it as Esc would.
    func windowDidResignKey(_ notification: Notification) {
        canvas.cancelGesture()
    }

    func windowDidBecomeKey(_ notification: Notification) {
        ColorPanelController.shared.editorBecameKey(self)
    }

    func windowWillClose(_ notification: Notification) {
        ColorPanelController.shared.editorWillClose(self)
        NotificationCenter.default.removeObserver(self, name: NSView.frameDidChangeNotification,
                                                  object: scrollView.contentView)
        deleteCaptureFile()
        onClose?(self)
    }

    // MARK: - Custom colour

    /// The toolbar's custom swatch: applies the last custom colour (if any) like a swatch, then opens the macOS
    /// colour panel on the colour now shown, working for this editor, next to `view` (the swatch).
    func showColorPanel(from view: NSView) {
        if let last = CustomColor.shared.last { state.setColor(last) }
        ColorPanelController.shared.show(for: self, color: state.displayedStyle.color, anchor: view)
    }

    /// A pick in the colour panel: remembered as the custom colour and applied like a swatch (recolours the
    /// selection as one undo step, sets the colour for new annotations of its tool).
    /// Ignored while a sheet is attached (Save panel, close prompt), like every other editor action.
    func applyPanelColor(_ color: StyleColor) {
        guard window?.attachedSheet == nil else { return }
        CustomColor.shared.last = color
        state.setColor(color)
    }

    /// Delete Screenshot (toolbar trash button, File menu, ⌘⌫): throws a capture away at once, with no prompt
    /// even when annotations weren't copied or saved, and writes nothing to the screenshot folder whatever the
    /// auto-save setting. `close()` skips the close gate (`windowShouldClose`), so neither auto-save nor the
    /// unsaved-changes sheet runs; `windowWillClose` deletes the temporary file as on any close.
    /// Only for captures (an opened image is the user's own file), and never behind a sheet.
    func deleteScreenshot() {
        guard isCapture, let window, window.attachedSheet == nil else { return }
        canvas.cancelGesture()
        window.close()
    }

    @objc func deleteScreenshot(_ sender: Any?) { deleteScreenshot() }

    /// Deletes the temporary capture file, if any. Called on window close and on app quit.
    func deleteCaptureFile() {
        if let captureURL { try? FileManager.default.removeItem(at: captureURL) }
        captureURL = nil
    }

    /// Commits an open text edit, then reports whether closing now would lose annotations or a crop
    /// (the same condition as the close sheet). Used by the quit prompt.
    func commitAndCheckUnsaved() -> Bool {
        canvas.commitTextEdit()
        return state.hasUnsavedWork
    }

    // MARK: - Export

    /// Auto-save: commits an open text edit, then, if `AutoSaveRule` says so, writes the full-resolution PNG
    /// (same pixels as ⌘S) to the screenshot folder under a name that overwrites nothing: the capture time for
    /// captures, now for opened images. Returns the file written, nil when nothing needed saving, or an
    /// `AutoSaveFailure`. Only a write that succeeded records the save.
    func autoSaveIfNeeded() -> Result<URL?, Error> {
        canvas.commitTextEdit()
        guard AutoSaveRule.shouldSave(isCapture: isCapture, current: DocumentContent(state.document),
                                      savedToFile: state.savedToFileContent) else { return .success(nil) }
        switch ScreenshotSaver.save(state.document, capturedAt: isCapture ? createdAt : Date()) {
        case .success(let url):
            state.markSavedToFile()
            return .success(url)
        case .failure(let failure):
            return .failure(failure)
        }
    }

    nonisolated static let autoSaveFailedAdvice = "Save it elsewhere with ⌘S, or turn off auto-save in Settings."

    /// The sheet for a failed auto-save (on close, or when a dismissed floating thumbnail couldn't be saved and
    /// opened this editor instead): the reason, then `advice`. The window stays open.
    func showSaveFailed(_ error: Error, advice: String = autoSaveFailedAdvice) {
        guard let window else { return }
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = "Couldn’t save the screenshot"
        alert.informativeText = AutoSaveFailure.explanation(of: error) + "\n\n" + advice
        alert.beginSheetModal(for: window)
    }

    /// Copies the flattened image (PNG + TIFF) and flashes "Copied". An open text edit is committed first.
    /// Only a copy that reached the pasteboard records the export. Returns whether it did.
    @discardableResult
    func copyImage(_ scale: ExportScale) -> Bool {
        canvas.commitTextEdit()
        guard Exporter.copy(state.document, scale: scale) else {
            showCopyFailed()
            return false
        }
        state.markExported()
        copiedPill.flash()
        return true
    }

    /// Tells the user the clipboard write failed. The window stays open, also on the Copy & Close path.
    private func showCopyFailed() {
        guard let window else { return }
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = "Couldn’t copy the image"
        alert.informativeText = "The image couldn’t be put on the clipboard. Try again."
        alert.beginSheetModal(for: window)
    }

    /// Saves a full-resolution PNG through a save sheet (default name, opening at the save folder). Only a save that wrote the
    /// file records the export.
    func saveImage() {
        canvas.commitTextEdit()
        guard let window, window.attachedSheet == nil else { return }
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.png]
        panel.directoryURL = SaveFolder.current()
        // A capture is named for the moment of the shot; an opened image for now (as auto-save does).
        panel.nameFieldStringValue = Exporter.defaultFileName(for: isCapture ? createdAt : Date())
        panel.beginSheetModal(for: window) { [weak self] response in
            guard response == .OK, let url = panel.url, let self else { return }
            do {
                try Exporter.save(self.state.document, to: url)
                self.state.markSavedToFile()
            } catch {
                NSAlert(error: error).beginSheetModal(for: window)
            }
        }
    }

    /// Writes the flattened PNG (full resolution, the screenshot's name) to a fresh share temp file
    /// (`ShareFile`) and opens the macOS share picker on it, anchored to `view`/`rect`. An open text edit is
    /// committed first. The file is not deleted here: a service may read it after the picker closes; the
    /// launch sweep removes it. Choosing a service records the export (`sharingServicePicker(_:didChoose:)`).
    func shareImage(from view: NSView, rect: NSRect) {
        canvas.commitTextEdit()
        guard let window, window.attachedSheet == nil else { return }
        let url: URL
        do {
            url = try ShareFile.write(state.document, capturedAt: createdAt).url
        } catch {
            let alert = NSAlert()
            alert.alertStyle = .warning
            alert.messageText = "Couldn’t share the image"
            alert.informativeText = error.localizedDescription
            alert.beginSheetModal(for: window)
            return
        }
        let picker = NSSharingServicePicker(items: [url])
        picker.delegate = self
        sharePicker = picker
        picker.show(relativeTo: rect, of: view, preferredEdge: .minY)
    }

    func sharingServicePicker(_ picker: NSSharingServicePicker, didChoose service: NSSharingService?) {
        if service != nil { state.markExported() }
        if sharePicker === picker { sharePicker = nil }
    }

    // Main-menu actions. They reach the controller through the responder chain when nothing closer to the
    // focus handles them: Edit ▸ Copy (`copy:`) is taken by a focused text field, and copies the image at
    // 2× when the canvas (or a toolbar control) has focus. The shortcuts with canvas focus are in
    // `shortcutAction(for:)`.
    @objc func copy(_ sender: Any?) { copyImage(.full) }
    @objc func copyOneX(_ sender: Any?) { copyImage(.oneX) }
    @objc func saveDocument(_ sender: Any?) { saveImage() }

    /// After every toolbar action: hands keyboard focus back to the editor, so its shortcuts
    /// (`handleKeyEquivalent`) keep working even if a toolbar control took focus (Full Keyboard Access).
    /// While an inline text edit is open its text view gets focus instead of the canvas, so e.g. picking
    /// a colour while typing doesn't end the edit. Nothing changes while a sheet (Save panel, close
    /// prompt) is attached.
    private func focusEditor() {
        guard let window, window.attachedSheet == nil else { return }
        if let editor = canvas.textEditor {
            editor.focus()
        } else if window.firstResponder !== canvas {
            window.makeFirstResponder(canvas)
        }
    }

    // MARK: - Key equivalents

    /// What each command of the core shortcut table (`Shortcuts.all`, which holds the chords) does: its main-menu
    /// item, and how this window handles its chord while the canvas or the inline text editor has focus
    /// (`handleKeyEquivalent`).
    /// - `editor`: runs after an open text edit is committed, so e.g. ⌘C while typing copies the image
    ///   including that text.
    /// - `textEditing`: while a text edit is open, runs instead of `editor` and without committing; the same
    ///   as the main menu's Cut / Paste / Select All would do. ⌘Z / ⇧⌘Z undo and redo typing only; with
    ///   nothing left they do nothing (never the document). ⌘C has none: it commits the edit and copies the image.
    /// A command with neither (Settings, Quit, Open) is left to the main menu.
    /// Undo / Redo name `CanvasNSView` only to spell the `undo:` / `redo:` selectors. Every item is
    /// nil-targeted, so whichever responder has focus (canvas, a text field) handles it; Open Image… has no
    /// handler in the window and goes on to the main menu, whose item targets `OpenImageResponder` explicitly.
    static func shortcutAction(for command: ShortcutCommand) -> ShortcutAction {
        switch command {
        case .settings:
            ShortcutAction("Settings…", #selector(SettingsResponder.showSettings(_:)))
        case .closeAllWindows:
            ShortcutAction("Close All Windows", #selector(CloseAllWindowsResponder.closeAllWindows(_:)))
        case .quit:
            ShortcutAction("Quit MarkShot", #selector(NSApplication.terminate(_:)))
        case .open:
            ShortcutAction("Open Image…", #selector(OpenImageResponder.openImage(_:)))
        case .close:
            ShortcutAction("Close", #selector(NSWindow.performClose(_:)), editor: { $0.window?.performClose(nil) })
        case .deleteScreenshot:
            // While typing, ⌘⌫ keeps its text meaning (delete to the start of the line).
            ShortcutAction("Delete Screenshot", #selector(deleteScreenshot(_:)), editor: { $0.deleteScreenshot() },
                           textEditing: { $0.sendToTextEditor(#selector(NSResponder.deleteToBeginningOfLine(_:))) })
        case .save:
            ShortcutAction("Save…", #selector(saveDocument(_:)), editor: { $0.saveImage() })
        case .undo:
            ShortcutAction("Undo", #selector(CanvasNSView.undo(_:)), editor: { $0.undo() },
                           textEditing: { $0.canvas.textEditor?.undoTyping() })
        case .redo:
            ShortcutAction("Redo", #selector(CanvasNSView.redo(_:)), editor: { $0.redo() },
                           textEditing: { $0.canvas.textEditor?.redoTyping() })
        case .cut:
            ShortcutAction("Cut", #selector(NSText.cut(_:)),
                           textEditing: { $0.sendToTextEditor(#selector(NSText.cut(_:))) })
        case .copy:
            ShortcutAction("Copy", #selector(NSText.copy(_:)), editor: { $0.copyImage(.full) })
        case .copyOneX:
            ShortcutAction("Copy 1×", #selector(copyOneX(_:)), editor: { $0.copyImage(.oneX) })
        case .paste:
            ShortcutAction("Paste", #selector(NSText.paste(_:)),
                           textEditing: { $0.sendToTextEditor(#selector(NSText.paste(_:))) })
        case .selectAll:
            ShortcutAction("Select All", #selector(NSText.selectAll(_:)),
                           textEditing: { $0.sendToTextEditor(#selector(NSText.selectAll(_:))) })
        case .zoomIn:
            ShortcutAction("Zoom In", #selector(zoomIn(_:)), editor: { $0.zoomIn(nil) })
        case .zoomOut:
            ShortcutAction("Zoom Out", #selector(zoomOut(_:)), editor: { $0.zoomOut(nil) })
        case .zoomToFit:
            ShortcutAction("Zoom to Fit", #selector(zoomToFit(_:)), editor: { $0.zoomToFit(nil) })
        }
    }

    private func sendToTextEditor(_ action: Selector) {
        NSApp.sendAction(action, to: window?.firstResponder, from: self)
    }

    /// Document undo. Does nothing while a mouse gesture is in progress (the key is still consumed).
    private func undo() {
        guard !canvas.isGestureActive else { return }
        if state.undoManager.canUndo { state.undoManager.undo() }
    }

    private func redo() {
        guard !canvas.isGestureActive else { return }
        if state.undoManager.canRedo { state.undoManager.redo() }
    }

    /// The editor's own shortcuts apply only to this window's events, with no sheet attached (Save panel,
    /// close prompt), while the canvas or the inline text editor is first responder. Anything else returns
    /// false, so the event takes the normal route: the key window, then the main menu, whose nil-targeted
    /// items go to whatever has focus (e.g. ⌘C in a text field copies its text, not the image).
    private func editorHasKeyFocus(for event: NSEvent) -> Bool {
        guard let window, event.window === window, window.attachedSheet == nil else { return false }
        let responder = window.firstResponder
        return responder === canvas || canvas.textEditor?.isTextView(responder) == true
    }

    private func handleKeyEquivalent(_ event: NSEvent) -> Bool {
        guard editorHasKeyFocus(for: event), let held = KeyModifiers(event.modifierFlags),
              let command = Shortcuts.command(matching: event.charactersIgnoringModifiers, modifiers: held)
        else { return false }
        let action = Self.shortcutAction(for: command)
        if canvas.isEditingText, let textEditing = action.textEditing {
            textEditing(self)
            return true
        }
        guard let editor = action.editor else { return false }
        canvas.commitTextEdit()
        editor(self)
        return true
    }

    // MARK: - Zoom

    @objc private func clipViewFrameDidChange(_ notification: Notification) {
        layoutCanvas()
    }

    /// Re-lays out the canvas whenever the shown part of the image changes (crop applied or undone,
    /// crop tool chosen or left). Only a change to the document's crop (apply, undo, redo) also refits
    /// the window; choosing or leaving the crop tool does not.
    /// Reads just the crop and the tool, which `visibleImageRect` derives from. `document` is a value
    /// type, so Observation still reports every document edit here; edits that leave the shown rect
    /// unchanged (annotations, export marks) are filtered out and do no work.
    private func observeVisibleRect() {
        withObservationTracking {
            _ = state.document.cropRect
            _ = state.tool
        } onChange: { [weak self] in
            Task { @MainActor in
                guard let self else { return }
                let crop = self.state.document.cropRect
                let visible = self.state.visibleImageRect
                let cropChanged = crop != self.fittedCrop
                if cropChanged {
                    self.fittedCrop = crop
                    self.fitWindowToCrop()
                }
                if cropChanged || visible != self.laidOutVisibleRect {
                    self.laidOutVisibleRect = visible
                    self.layoutCanvas()
                }
                self.observeVisibleRect()
            }
        }
    }

    /// Fit: canvas fills the clip view. Fixed: canvas is the zoomed visible rect (crop or whole image,
    /// at least the clip size) and scrolls.
    private func layoutCanvas() {
        let clip = scrollView.contentView.bounds.size
        let size: NSSize
        switch state.zoom {
        case .fit:
            size = clip
        case .fixed(let zoom):
            let image = state.visibleImageRect.size
            size = NSSize(width: max(clip.width, (image.width * zoom).rounded(.up)),
                          height: max(clip.height, (image.height * zoom).rounded(.up)))
        }
        if canvas.frame.size != size { canvas.setFrameSize(size) }
        canvas.needsDisplay = true
        // The transform can change without a frame change (e.g. View ▸ Zoom while the clip view is larger
        // than the image), so the inline text editor is re-laid out here too, not only in setFrameSize.
        canvas.syncTextEditor()
    }

    @objc func zoomIn(_ sender: Any?) { setZoom(canvas.transform.zoom * Self.zoomStep) }

    @objc func zoomOut(_ sender: Any?) { setZoom(canvas.transform.zoom / Self.zoomStep) }

    @objc func zoomToFit(_ sender: Any?) {
        state.zoom = .fit
        layoutCanvas()
    }

    /// Sets a fixed zoom (clamped to 10%–800% of actual size), keeping the visible center in place.
    private func setZoom(_ zoom: CGFloat) {
        let actual = 1 / state.document.scale
        let clamped = min(max(zoom, actual / 10), actual * 8)
        let visible = scrollView.contentView.bounds
        let centerInImage = canvas.transform.toImage(CGPoint(x: visible.midX, y: visible.midY))

        state.zoom = .fixed(clamped)
        layoutCanvas()

        let center = canvas.transform.toView(centerInImage)
        canvas.scroll(CGPoint(x: center.x - visible.width / 2, y: center.y - visible.height / 2))
    }
}

extension EditorWindowController: NSMenuItemValidation {
    /// Delete Screenshot is enabled only for a capture with no sheet attached.
    /// Copy, Copy 1×, Save and the zoom items do nothing useful behind a sheet (the Save panel or the close
    /// prompt): they would copy the image from under the panel or zoom a canvas the user can't work with, so
    /// they are disabled while one is attached. (Their key equivalents are gated by `editorHasKeyFocus`.)
    func validateMenuItem(_ menuItem: NSMenuItem) -> Bool {
        switch menuItem.action {
        case #selector(copy(_:)), #selector(copyOneX(_:)), #selector(saveDocument(_:)),
             #selector(zoomIn(_:)), #selector(zoomOut(_:)), #selector(zoomToFit(_:)):
            return window?.attachedSheet == nil
        case #selector(deleteScreenshot(_:)):
            return isCapture && window?.attachedSheet == nil
        default:
            return true
        }
    }
}

/// The app side of one shortcut-table command (see `EditorWindowController.shortcutAction(for:)`).
@MainActor
struct ShortcutAction {
    let menuTitle: String
    /// The main-menu item's action, sent nil-targeted to whatever has focus.
    let selector: Selector
    let editor: ((EditorWindowController) -> Void)?
    let textEditing: ((EditorWindowController) -> Void)?

    init(_ menuTitle: String, _ selector: Selector, editor: ((EditorWindowController) -> Void)? = nil,
         textEditing: ((EditorWindowController) -> Void)? = nil) {
        self.menuTitle = menuTitle
        self.selector = selector
        self.editor = editor
        self.textEditing = textEditing
    }
}

/// The app-level Open Image… action. Its menu item is nil-targeted, so the action travels up the responder
/// chain to the app delegate, which implements it; the editor never names the app layer.
@MainActor @objc protocol OpenImageResponder {
    func openImage(_ sender: Any?)
}

/// The app-level Settings… action; like Open Image…, its main-menu item targets the coordinator explicitly.
@MainActor @objc protocol SettingsResponder {
    func showSettings(_ sender: Any?)
}

/// The app-level Close All Windows action (⌘Q). MarkShot is a menu bar app, so ⌘Q closes its windows and keeps
/// it running; like Settings…, its main-menu item targets the coordinator explicitly.
@MainActor @objc protocol CloseAllWindowsResponder {
    func closeAllWindows(_ sender: Any?)
}

private extension KeyModifiers {
    /// An event's modifiers (see `KeyModifiers.init?(raw:)`), mapped through the core mirror's raw value.
    init?(_ flags: NSEvent.ModifierFlags) {
        self.init(raw: RawModifierFlags(rawValue: flags.intersection(.deviceIndependentFlagsMask).rawValue))
    }
}

extension NSEvent.ModifierFlags {
    /// A chord's modifiers as a menu item's `keyEquivalentModifierMask`.
    init(_ modifiers: KeyModifiers) {
        self.init(rawValue: modifiers.raw.rawValue)
    }
}

/// Offers key equivalents to the editor before the main menu sees them.
private final class EditorWindow: NSWindow {
    var keyEquivalentHandler: ((NSEvent) -> Bool)?

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        if event.type == .keyDown, keyEquivalentHandler?(event) == true { return true }
        return super.performKeyEquivalent(with: event)
    }
}
