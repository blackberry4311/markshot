import SwiftUI
import AppKit
import MarkShotCore

/// A shortcut field for one capture mode. Click it (or press Space while it has focus) and type a shortcut:
/// Esc cancels, ⌫ or ⌦ with no modifiers clears the shortcut, anything else is assigned through `AppSettings`.
/// `message` receives the reason a shortcut was refused, or nil.
struct ShortcutRecorder: NSViewRepresentable {
    let mode: CaptureMode
    let binding: HotkeyBinding?
    @Binding var message: String?

    func makeNSView(context: Context) -> ShortcutRecorderView {
        let view = ShortcutRecorderView(mode: mode)
        view.setAccessibilityLabel(mode.title)
        return view
    }

    func updateNSView(_ view: ShortcutRecorderView, context: Context) {
        view.binding = binding
        view.onMessage = { message = $0 }
    }
}

final class ShortcutRecorderView: NSView {
    static let invalidMessage = "Use at least one of ⌘, ⌃ or ⌥."
    static func takenMessage(by mode: CaptureMode) -> String { "Already used by \(mode.title)." }

    private let mode: CaptureMode
    var binding: HotkeyBinding? {
        didSet { if binding != oldValue { refresh() } }
    }
    var onMessage: (String?) -> Void = { _ in }
    private(set) var isRecording = false
    private var windowObservers: [NSObjectProtocol] = []

    init(mode: CaptureMode) {
        self.mode = mode
        super.init(frame: NSRect(x: 0, y: 0, width: 160, height: 24))
        setAccessibilityRole(.button)
        refresh()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override var intrinsicContentSize: NSSize { NSSize(width: 160, height: 24) }
    override var acceptsFirstResponder: Bool { true }
    override var focusRingMaskBounds: NSRect { bounds }
    override func drawFocusRingMask() {
        NSBezierPath(roundedRect: bounds.insetBy(dx: 0.5, dy: 0.5), xRadius: 6, yRadius: 6).fill()
    }

    // MARK: - Recording

    private func startRecording() {
        guard !isRecording else { return }
        if window?.firstResponder !== self { window?.makeFirstResponder(self) }
        isRecording = true
        AppSettings.shared.beginRecording()
        onMessage(nil)
        refresh()
    }

    private func stopRecording() {
        guard isRecording else { return }
        isRecording = false
        AppSettings.shared.endRecording()
        refresh()
    }

    /// Handles one key press while recording.
    private func record(_ event: NSEvent) {
        // Device-dependent bits (left/right modifier keys) are dropped first, as in the editor.
        let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
        let held = KeyModifiers(raw: RawModifierFlags(rawValue: flags.rawValue))
        if event.keyCode == 53 {  // Esc
            onMessage(nil)
            stopRecording()
            return
        }
        if event.keyCode == 51 || event.keyCode == 117, held == [] {  // ⌫ / ⌦ alone
            _ = AppSettings.shared.assign(nil, to: mode)
            onMessage(nil)
            stopRecording()
            return
        }
        guard let held else {  // a modifier the shortcut model doesn't know (e.g. Help)
            onMessage(Self.invalidMessage)
            return
        }
        switch AppSettings.shared.assign(HotkeyBinding(keyCode: event.keyCode, modifiers: held), to: mode) {
        case .ok:
            onMessage(nil)
            stopRecording()
        case .invalid:
            onMessage(Self.invalidMessage)
        case .taken(let owner):
            onMessage(Self.takenMessage(by: owner))
        }
    }

    // MARK: - Events

    override func mouseDown(with event: NSEvent) {
        if isRecording {
            onMessage(nil)
            stopRecording()
        } else {
            startRecording()
        }
    }

    override func keyDown(with event: NSEvent) {
        if isRecording {
            record(event)
        } else if event.keyCode == 49 || event.keyCode == 36 {  // Space or Return starts recording
            startRecording()
        } else {
            super.keyDown(with: event)
        }
    }

    /// ⌘-chords arrive here before the main menu sees them, so they can be recorded too.
    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        guard isRecording, event.type == .keyDown, window?.firstResponder === self else {
            return super.performKeyEquivalent(with: event)
        }
        record(event)
        return true
    }

    override func resignFirstResponder() -> Bool {
        stopRecording()
        return super.resignFirstResponder()
    }

    /// Recording also ends when the window closes or stops being key, so the global shortcuts are never left
    /// suspended.
    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        for observer in windowObservers { NotificationCenter.default.removeObserver(observer) }
        windowObservers = []
        guard let window else {
            stopRecording()
            return
        }
        for name in [NSWindow.willCloseNotification, NSWindow.didResignKeyNotification] {
            windowObservers.append(NotificationCenter.default.addObserver(
                forName: name, object: window, queue: .main) { [weak self] _ in
                    MainActor.assumeIsolated { self?.stopRecording() }
                })
        }
    }

    // MARK: - Drawing

    private var title: String {
        if isRecording { return "Type shortcut…" }
        guard let binding else { return "Record Shortcut" }
        return KeyLabel.display(binding)
    }

    private func refresh() {
        setAccessibilityValue(title)
        needsDisplay = true
    }

    override func draw(_ dirtyRect: NSRect) {
        let shape = NSBezierPath(roundedRect: bounds.insetBy(dx: 0.5, dy: 0.5), xRadius: 6, yRadius: 6)
        (isRecording ? NSColor.controlAccentColor.withAlphaComponent(0.15) : NSColor.controlBackgroundColor).setFill()
        shape.fill()
        (isRecording ? NSColor.controlAccentColor : NSColor.separatorColor).setStroke()
        shape.lineWidth = 1
        shape.stroke()

        let dim = isRecording || binding == nil
        let attributes: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: NSFont.systemFontSize),
            .foregroundColor: dim ? NSColor.secondaryLabelColor : NSColor.labelColor,
        ]
        let text = NSAttributedString(string: title, attributes: attributes)
        let size = text.size()
        text.draw(at: NSPoint(x: bounds.midX - size.width / 2, y: bounds.midY - size.height / 2))
    }
}
