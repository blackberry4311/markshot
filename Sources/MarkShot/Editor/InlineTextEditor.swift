import AppKit
import MarkShotCore

/// A borderless text view laid over a text or callout annotation while its text is edited.
/// It owns no document state: the canvas decides what to commit. Enter inserts a newline;
/// Esc asks the canvas to commit (`onCommit`). Typing has its own undo history, separate from the
/// document's, which is discarded when the editor is removed.
@MainActor
final class InlineTextEditor: NSObject, NSTextViewDelegate {
    /// The annotation as it was when editing began (for a new one, the uncommitted draft).
    let original: Annotation
    /// True when `original` is not in the document yet.
    let isNew: Bool

    /// Esc pressed.
    var onCommit: (() -> Void)?
    /// The text changed; the canvas re-lays out the editor and redraws.
    var onTextChange: (() -> Void)?

    private let textView = EditorTextView(frame: .zero)
    /// Holds the text view and clips it to the visible area (the crop), in the canvas's coordinates.
    private let clipView = TextClipView(frame: .zero)
    private var appliedLook: Look?

    private struct Look: Equatable {
        let fontSize: CGFloat
        let color: PaletteColor
        let isCallout: Bool
    }

    init(annotation: Annotation, isNew: Bool) {
        original = annotation
        self.isNew = isNew
        super.init()
        configureTextView()
        textView.string = annotation.text ?? ""
    }

    var string: String { textView.string }

    /// Whether `responder` is this editor's text view (used to tell when the inline editor has focus).
    func isTextView(_ responder: NSResponder?) -> Bool { responder === textView }

    func install(in view: NSView) {
        clipView.addSubview(textView)
        view.addSubview(clipView)
        textView.window?.makeFirstResponder(textView)
        textView.setSelectedRange(NSRange(location: (textView.string as NSString).length, length: 0))
    }

    func remove() {
        textView.removeFromSuperview()
        clipView.removeFromSuperview()
        textView.discardTypingUndo()
    }

    /// Undoes the last typing step, if any. Never reaches the document's undo history.
    func undoTyping() { textView.undoTyping() }

    /// Redoes the last undone typing step, if any.
    func redoTyping() { textView.redoTyping() }

    /// Matches the renderer: bold system font at `fontSize × scale` image px shown at `× zoom`, text box
    /// top-left at `annotation.textFrame`, white on the color for callouts, the color with a white halo for text.
    /// `clip` is the visible area in the canvas's view points: the text view is clipped to it.
    func layout(for annotation: Annotation, scale: CGFloat, transform: CanvasTransform, clip: NSRect) {
        if clipView.frame != clip { clipView.frame = clip }
        guard let frame = annotation.textFrame(scale: scale) else { return }
        let fontSize = annotation.style.fontSize * scale * transform.zoom
        let ctFont = TextLayout.font(ofSize: fontSize)
        let font = ctFont as NSFont
        let lineHeight = TextLayout.lineHeight(of: ctFont)

        let isCallout: Bool
        if case .callout = annotation.kind { isCallout = true } else { isCallout = false }
        let color = isCallout ? NSColor.white : NSColor(cgColor: annotation.style.color.cgColor) ?? .red

        let paragraph = NSMutableParagraphStyle()
        paragraph.minimumLineHeight = lineHeight
        paragraph.maximumLineHeight = lineHeight
        var attributes: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: color,
                                                         .paragraphStyle: paragraph]
        if !isCallout {
            let halo = NSShadow()
            halo.shadowColor = .white
            halo.shadowBlurRadius = 2 * scale * transform.zoom
            halo.shadowOffset = .zero
            attributes[.shadow] = halo
        }
        // Restyle only when the look changes, so typing (and marked text from input methods) is left alone.
        let look = Look(fontSize: fontSize, color: annotation.style.color, isCallout: isCallout)
        if look != appliedLook {
            appliedLook = look
            textView.typingAttributes = attributes
            if let storage = textView.textStorage {
                storage.setAttributes(attributes, range: NSRange(location: 0, length: storage.length))
            }
            textView.insertionPointColor = color
        }

        let origin = transform.toView(frame.origin)
        // A little extra width so the caret after the last glyph is not clipped.
        let caret = max(2, fontSize * 0.2)
        // Canvas points → the clipping container's coordinates (both flipped).
        let newFrame = NSRect(x: origin.x - clip.minX, y: origin.y - clip.minY,
                              width: (frame.width * transform.zoom + caret).rounded(.up),
                              height: (frame.height * transform.zoom).rounded(.up))
        if textView.frame != newFrame { textView.frame = newFrame }
    }

    // MARK: - NSTextViewDelegate

    func textDidChange(_ notification: Notification) {
        onTextChange?()
    }

    func textView(_ textView: NSTextView, doCommandBy selector: Selector) -> Bool {
        // Esc arrives as cancelOperation: (NSTextView may turn it into complete:).
        if selector == #selector(NSResponder.cancelOperation(_:)) || selector == #selector(NSTextView.complete(_:)) {
            onCommit?()
            return true
        }
        return false
    }

    // MARK: - Setup

    private func configureTextView() {
        textView.delegate = self
        // Re-lay out after a typing undo/redo without relying on it posting a text-change notification.
        // The undo may restore text with attributes from before a mid-edit restyle, so forget the applied look
        // to have the next layout set them again.
        textView.onTypingUndoRedo = { [weak self] in
            self?.appliedLook = nil
            self?.onTextChange?()
        }
        textView.drawsBackground = false
        textView.isRichText = false
        textView.importsGraphics = false
        textView.usesFontPanel = false
        // Typing registers on the text view's private undo manager, never on the document's.
        textView.allowsUndo = true
        textView.isAutomaticQuoteSubstitutionEnabled = false
        textView.isAutomaticDashSubstitutionEnabled = false
        textView.isAutomaticTextReplacementEnabled = false
        textView.isAutomaticSpellingCorrectionEnabled = false
        textView.isContinuousSpellCheckingEnabled = false
        textView.isGrammarCheckingEnabled = false
        textView.focusRingType = .none
        textView.textContainerInset = .zero
        // No wrapping: lines break only at newlines, like `TextLayout`. The frame is set by `layout`.
        textView.isHorizontallyResizable = false
        textView.isVerticallyResizable = false
        if let container = textView.textContainer {
            container.lineFragmentPadding = 0
            container.widthTracksTextView = false
            container.heightTracksTextView = false
            container.size = NSSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude)
        }
    }
}

/// The inline editor's clipping container: flipped like the canvas, clips its text view to its bounds, and
/// lets clicks outside the text view fall through to the canvas (which commits the edit).
@MainActor
private final class TextClipView: NSView {
    override init(frame: NSRect) {
        super.init(frame: frame)
        clipsToBounds = true
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override var isFlipped: Bool { true }

    override func hitTest(_ point: NSPoint) -> NSView? {
        let hit = super.hitTest(point)
        return hit === self ? nil : hit
    }
}

/// The text view with its own undo manager, so typing never enters the document's history.
/// The menu's Undo / Redo (nil-targeted, so they reach the first responder) undo typing only; with nothing
/// left to undo they are disabled and do nothing, rather than falling through to the document.
/// Keyboard ⌘Z / ⇧⌘Z reach `undoTyping` / `redoTyping` through the window's key commands.
@MainActor
private final class EditorTextView: NSTextView {
    private let typingUndoManager = UndoManager()
    /// Called after a typing undo or redo actually ran.
    var onTypingUndoRedo: (() -> Void)?

    override var undoManager: UndoManager? { typingUndoManager }

    func undoTyping() {
        guard typingUndoManager.canUndo else { return }
        typingUndoManager.undo()
        onTypingUndoRedo?()
    }

    func redoTyping() {
        guard typingUndoManager.canRedo else { return }
        typingUndoManager.redo()
        onTypingUndoRedo?()
    }

    func discardTypingUndo() {
        typingUndoManager.removeAllActions()
    }

    @objc func undo(_ sender: Any?) { undoTyping() }

    @objc func redo(_ sender: Any?) { redoTyping() }

    override func validateUserInterfaceItem(_ item: NSValidatedUserInterfaceItem) -> Bool {
        switch item.action {
        case #selector(undo(_:)):
            (item as? NSMenuItem)?.title = typingUndoManager.undoMenuItemTitle
            return typingUndoManager.canUndo
        case #selector(redo(_:)):
            (item as? NSMenuItem)?.title = typingUndoManager.redoMenuItemTitle
            return typingUndoManager.canRedo
        default:
            return super.validateUserInterfaceItem(item)
        }
    }
}
