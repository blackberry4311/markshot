import AppKit
import Observation
import MarkShotCore

/// Displays the document plus the in-progress gesture and the selection. Flipped so view space is
/// y-down like image space; all mapping goes through `transform` (`CanvasTransform`).
/// Only `state.visibleImageRect` is shown (the crop, once applied); coordinates stay full-image pixels.
/// Mouse and keyboard handling live in `CanvasNSView+Input.swift`, inline text editing in
/// `CanvasNSView+TextEditing.swift`.
@MainActor
final class CanvasNSView: NSView {
    /// A mouse gesture in progress. Move/resize keep the annotation as it was at mouse-down and derive
    /// `current` from it on every drag; nothing reaches the document until mouse-up.
    enum Gesture {
        case drawing(DrawingSession)
        case moving(original: Annotation, start: CGPoint, current: Annotation)
        case resizing(original: Annotation, handle: Handle, current: Annotation)
        /// Crop tool drag; the result becomes `pendingCrop` on mouse-up.
        case cropping(DrawingSession)
    }

    static let handleSize: CGFloat = 8
    /// Click tolerance for selecting, in view points.
    static let hitTolerance: CGFloat = 6
    /// How much of a moved annotation stays on the visible image, per axis, in points (× scale = image px).
    static let minVisibleOnMove: CGFloat = 16

    var state: EditorState {
        didSet { needsDisplay = true }
    }

    var gesture: Gesture? {
        didSet { needsDisplay = true }
    }

    /// True while a draw, crop, move or resize drag is in progress. Undo and redo do nothing meanwhile.
    var isGestureActive: Bool { gesture != nil }

    /// The text field over the annotation whose text is being edited, if any.
    var textEditor: InlineTextEditor? {
        didSet { needsDisplay = true }
    }

    /// Crop tool only: the crop Enter would apply (nil = no crop). Starts as the document's crop.
    var pendingCrop: CGRect? {
        didSet { needsDisplay = true }
    }

    /// The tool as of the last tool-change notification, so `observeTool` knows what it switched from.
    var observedTool: Tool

    init(state: EditorState) {
        self.state = state
        self.observedTool = state.tool
        super.init(frame: .zero)
        observeTool()
        observeUndoRedo()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override var isFlipped: Bool { true }
    override var isOpaque: Bool { true }

    /// Image pixels → view points for the current zoom. The visible rect (crop or whole image) is
    /// centered when smaller than the view.
    var transform: CanvasTransform {
        let rect = state.visibleImageRect
        switch state.zoom {
        case .fit:
            return .fit(rect, scale: state.document.scale, in: bounds.size)
        case .fixed(let zoom):
            return .fixed(zoom: zoom, showing: rect, in: bounds.size)
        }
    }

    override func setFrameSize(_ newSize: NSSize) {
        super.setFrameSize(newSize)
        syncTextEditor()
    }

    /// The document as it should look right now: the gesture's preview, transient edit or text being
    /// edited applied to a copy, plus annotations to hide. `state.document` is untouched until a commit.
    private var displayDocument: (doc: MarkupDocument, excluding: Set<UUID>) {
        var doc = state.document
        var excluding: Set<UUID> = []
        switch gesture {
        case .drawing(let session):
            if let preview = session.preview { doc.add(preview) }
        case .moving(_, _, let current), .resizing(_, _, let current):
            doc.update(current)
        case .cropping, nil:
            break
        }
        if let edited = editedAnnotation {
            if case .callout = edited.kind {
                // The box (grown to the text so far) stays; its text is drawn by the editor.
                let box = edited.withText("", scale: doc.scale)
                if doc.annotation(id: box.id) == nil { doc.add(box) } else { doc.update(box) }
            } else {
                excluding.insert(edited.id)
            }
        }
        return (doc, excluding)
    }

    /// The backing scale feeds the shadow and the interpolation choice; redraw when the window changes screens.
    override func viewDidChangeBackingProperties() {
        super.viewDidChangeBackingProperties()
        needsDisplay = true
    }

    override func draw(_ dirtyRect: NSRect) {
        NSColor.underPageBackgroundColor.setFill()
        dirtyRect.fill()
        guard let ctx = NSGraphicsContext.current?.cgContext else { return }

        // Reading state inside the tracking closure redraws the view whenever that state changes.
        withObservationTracking {
            let t = transform
            let (doc, excluding) = displayDocument
            ctx.saveGState()
            ctx.translateBy(x: t.offset.x, y: t.offset.y)
            ctx.scaleBy(x: t.zoom, y: t.zoom)
            ctx.clip(to: state.visibleImageRect)
            // Crisp when each image pixel covers whole device pixels; smooth at any other zoom.
            // One device scale for both: device pixels per base unit, from the CTM when it is usable.
            let ctmScale = abs(ctx.ctm.a) / t.zoom
            let deviceScale = ctmScale > 0 && ctmScale.isFinite ? ctmScale : (window?.backingScaleFactor ?? 1)
            ctx.interpolationQuality = CanvasInterpolation.quality(zoom: t.zoom, backingScale: deviceScale)
            AnnotationRenderer.draw(doc, in: ctx, excluding: excluding, backingScale: deviceScale)
            ctx.restoreGState()

            if state.tool == .crop {
                drawCropOverlay(imageSize: doc.imageSize, transform: t)
            } else if textEditor == nil, let id = state.selection, let selected = doc.annotation(id: id) {
                drawSelection(selected, scale: doc.scale, transform: t)
            }
        } onChange: { [weak self] in
            Task { @MainActor in
                self?.needsDisplay = true
                self?.syncTextEditor()  // follows recolors, zoom and crop changes
            }
        }
    }

    /// The crop being drawn (or pending) outlined, with everything outside it dimmed 50%. A click that is not
    /// (yet) a real drag keeps showing the pending crop, which it will leave unchanged.
    private func drawCropOverlay(imageSize: CGSize, transform t: CanvasTransform) {
        let crop: CGRect?
        if case .cropping(let session) = gesture, !session.isCropClick {
            crop = session.currentRect
        } else {
            crop = pendingCrop
        }
        guard let crop else { return }
        let image = t.toView(CGRect(origin: .zero, size: imageSize))
        let rect = t.toView(crop)
        let dim = NSBezierPath(rect: image)
        dim.append(NSBezierPath(rect: rect))
        dim.windingRule = .evenOdd
        NSColor.black.withAlphaComponent(0.5).setFill()
        dim.fill()

        let outline = NSBezierPath(rect: rect.insetBy(dx: -0.5, dy: -0.5))
        outline.lineWidth = 1
        NSColor.white.setStroke()
        outline.stroke()
        outline.setLineDash([4, 3], count: 2, phase: 0)
        NSColor.black.setStroke()
        outline.stroke()
    }

    /// Dashed bounds outline plus square handles, in view points, clipped to the visible area (the crop).
    private func drawSelection(_ a: Annotation, scale: CGFloat, transform t: CanvasTransform) {
        NSGraphicsContext.saveGraphicsState()
        defer { NSGraphicsContext.restoreGraphicsState() }
        NSBezierPath(rect: t.toView(state.visibleImageRect)).addClip()

        let outline = NSBezierPath(rect: t.toView(a.bounds(scale: scale)).insetBy(dx: -0.5, dy: -0.5))
        outline.lineWidth = 1
        NSColor.white.setStroke()
        outline.stroke()
        outline.setLineDash([4, 3], count: 2, phase: 0)
        NSColor.controlAccentColor.setStroke()
        outline.stroke()

        let half = Self.handleSize / 2
        for point in a.handles(scale: scale).values {
            let c = t.toView(point)
            let square = NSBezierPath(rect: NSRect(x: (c.x - half).rounded() + 0.5, y: (c.y - half).rounded() + 0.5,
                                                   width: Self.handleSize - 1, height: Self.handleSize - 1))
            NSColor.white.setFill()
            square.fill()
            square.lineWidth = 1
            NSColor.controlAccentColor.setStroke()
            square.stroke()
        }
    }

    // MARK: - Cursor

    override func resetCursorRects() {
        addCursorRect(visibleRect, cursor: state.tool == .select ? .arrow : .crosshair)
    }

    /// Switching tools commits a text edit, updates the cursor and abandons any gesture of the previous
    /// tool. Choosing Crop starts from the document's current crop. Switching to a different tool other than
    /// Select then clears the selection (after the commit, which may select the edited text), so the toolbar
    /// shows and edits the new tool's style.
    private func observeTool() {
        withObservationTracking {
            _ = state.tool
        } onChange: { [weak self] in
            Task { @MainActor in
                guard let self else { return }
                self.commitTextEdit()
                self.gesture = nil
                let newTool = self.state.tool
                if Tool.shouldClearSelection(from: self.observedTool, to: newTool) {
                    self.state.selection = nil
                }
                self.observedTool = newTool
                self.pendingCrop = self.state.tool == .crop ? self.state.document.cropRect : nil
                self.window?.invalidateCursorRects(for: self)
                self.observeTool()
            }
        }
    }

    /// After an undo or redo in crop mode the pending crop goes back to the document's (restored) crop.
    private func observeUndoRedo() {
        withObservationTracking {
            _ = state.undoRedoCount
        } onChange: { [weak self] in
            Task { @MainActor in
                guard let self else { return }
                if self.state.tool == .crop, self.gesture == nil {
                    self.pendingCrop = self.state.document.cropRect
                }
                self.observeUndoRedo()
            }
        }
    }
}
