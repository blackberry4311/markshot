import AppKit
import SwiftUI
import MarkShotCore

/// One editor window per image: the SwiftUI toolbar above a scroll view whose document view is the canvas.
@MainActor
final class EditorWindowController: NSWindowController, NSWindowDelegate {
    private static let zoomStep: CGFloat = 1.25
    private static let minContentSize = NSSize(width: 320, height: 200)

    let state: EditorState
    /// The temporary capture file, if this editor came from a capture (deleted on close in a later task).
    var captureURL: URL?

    private let scrollView = NSScrollView()
    private let canvas: CanvasNSView
    private let toolbar: NSHostingView<EditorToolbar>

    init(state: EditorState) {
        self.state = state
        canvas = CanvasNSView(state: state)
        toolbar = NSHostingView(rootView: EditorToolbar(state: state))

        let window = EditorWindow(contentRect: NSRect(origin: .zero, size: Self.minContentSize),
                                  styleMask: [.titled, .closable, .miniaturizable, .resizable],
                                  backing: .buffered, defer: false)
        window.title = "MarkShot"
        window.isReleasedWhenClosed = false
        super.init(window: window)
        window.delegate = self
        window.keyEquivalentHandler = { [weak self] event in self?.handleKeyEquivalent(event) ?? false }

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
        placeWindow()
        layoutCanvas()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    // MARK: - Window

    private func makeContentView() -> NSView {
        let container = NSView()
        for view in [toolbar, scrollView] as [NSView] {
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
        ])
        return container
    }

    /// Canvas sized to the image's point size, capped at 85% of the visible frame (aspect kept), centered.
    /// The window is never narrower than the toolbar.
    private func placeWindow() {
        guard let window, let screen = Self.screenUnderMouse() else { return }
        let bar = toolbar.fittingSize
        window.contentMinSize = NSSize(width: max(Self.minContentSize.width, bar.width.rounded(.up)),
                                       height: Self.minContentSize.height + bar.height)
        let doc = state.document
        let pointSize = NSSize(width: doc.imageSize.width / doc.scale, height: doc.imageSize.height / doc.scale)
        let visible = screen.visibleFrame
        let chrome = window.frameRect(forContentRect: .zero).size
        let maxCanvas = NSSize(width: visible.width * 0.85 - chrome.width,
                               height: visible.height * 0.85 - chrome.height - bar.height)
        let factor = min(1, maxCanvas.width / max(pointSize.width, 1), maxCanvas.height / max(pointSize.height, 1))
        let content = NSSize(width: max(window.contentMinSize.width, (pointSize.width * factor).rounded()),
                             height: max(window.contentMinSize.height, (pointSize.height * factor).rounded() + bar.height))
        let frameSize = window.frameRect(forContentRect: NSRect(origin: .zero, size: content)).size
        window.setFrame(NSRect(x: (visible.midX - frameSize.width / 2).rounded(),
                               y: (visible.midY - frameSize.height / 2).rounded(),
                               width: frameSize.width, height: frameSize.height), display: false)
    }

    private static func screenUnderMouse() -> NSScreen? {
        let mouse = NSEvent.mouseLocation
        return NSScreen.screens.first { NSMouseInRect(mouse, $0.frame, false) } ?? NSScreen.main
    }

    func windowWillReturnUndoManager(_ window: NSWindow) -> UndoManager? {
        state.undoManager
    }

    func windowWillClose(_ notification: Notification) {
        NotificationCenter.default.removeObserver(self, name: NSView.frameDidChangeNotification,
                                                  object: scrollView.contentView)
        AppCoordinator.shared.editorDidClose(self)
    }

    // MARK: - Key equivalents

    /// Editor shortcuts handled by the window itself, so they work whatever the main menu contains.
    /// Later tasks extend this table (copy, save…).
    private static let keyCommands: [KeyCommand] = [
        KeyCommand(key: "z", modifiers: .command) { $0.undo() },
        KeyCommand(key: "z", modifiers: [.command, .shift]) { $0.redo() },
        KeyCommand(key: "+", modifiers: .command, ignoresShift: true) { $0.zoomIn(nil) },
        KeyCommand(key: "=", modifiers: .command, ignoresShift: true) { $0.zoomIn(nil) },
        KeyCommand(key: "-", modifiers: .command, ignoresShift: true) { $0.zoomOut(nil) },
        KeyCommand(key: "0", modifiers: .command) { $0.zoomToFit(nil) },
        KeyCommand(key: "w", modifiers: .command) { $0.window?.performClose(nil) },
    ]

    private func undo() {
        if state.undoManager.canUndo { state.undoManager.undo() }
    }

    private func redo() {
        if state.undoManager.canRedo { state.undoManager.redo() }
    }

    private func handleKeyEquivalent(_ event: NSEvent) -> Bool {
        guard let command = Self.keyCommands.first(where: { $0.matches(event) }) else { return false }
        command.action(self)
        return true
    }

    // MARK: - Zoom

    @objc private func clipViewFrameDidChange(_ notification: Notification) {
        layoutCanvas()
    }

    /// Fit: canvas fills the clip view. Fixed: canvas is the zoomed image size (at least the clip size) and scrolls.
    private func layoutCanvas() {
        let clip = scrollView.contentView.bounds.size
        let size: NSSize
        switch state.zoom {
        case .fit:
            size = clip
        case .fixed(let zoom):
            let image = state.document.imageSize
            size = NSSize(width: max(clip.width, (image.width * zoom).rounded(.up)),
                          height: max(clip.height, (image.height * zoom).rounded(.up)))
        }
        if canvas.frame.size != size { canvas.setFrameSize(size) }
        canvas.needsDisplay = true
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

/// A key equivalent: the character (ignoring modifiers) plus exact device-independent modifiers.
@MainActor
private struct KeyCommand {
    let key: String
    let modifiers: NSEvent.ModifierFlags
    /// For symbols such as "+" that need Shift on some layouts.
    var ignoresShift = false
    let action: (EditorWindowController) -> Void

    func matches(_ event: NSEvent) -> Bool {
        guard event.charactersIgnoringModifiers?.lowercased() == key else { return false }
        var flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
            .subtracting([.capsLock, .numericPad, .function])
        if ignoresShift { flags.remove(.shift) }
        return flags == modifiers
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
