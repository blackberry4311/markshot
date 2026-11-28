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
        didSet {
            if gesture == nil { dragSnapshot = nil; pendingSnapshotKey = nil }
            needsDisplay = true
        }
    }

    /// During a drag, everything that doesn't change, rendered once (see `drawDragLayered`).
    private var dragSnapshot: DragCache?
    /// The snapshot key of the last frame that had none: a snapshot is built only once the key holds for two
    /// frames in a row, so autoscroll or zooming mid-drag (a new key every frame) keeps the full redraw
    /// instead of rendering a snapshot per frame, and a click that never drags costs nothing extra.
    private var pendingSnapshotKey: DragCache.Key?

    private struct DragCache {
        struct Key: Equatable {
            let annotations: [Annotation]
            let excluding: Set<UUID>
            let visibleImageRect: CGRect
            let transform: CanvasTransform
            let rect: NSRect
            let deviceScale: CGFloat
            let colorSpace: CGColorSpace
            let appearance: NSAppearance.Name
        }
        let key: Key
        let image: CGImage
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
            // One device scale for the shadow and the interpolation choice: device pixels per view point, from
            // the CTM when it is usable.
            let ctmScale = abs(ctx.ctm.a)
            let deviceScale = ctmScale > 0 && ctmScale.isFinite ? ctmScale : (window?.backingScaleFactor ?? 1)
            if !drawDragLayered(in: ctx, dirtyRect: dirtyRect, transform: t, deviceScale: deviceScale) {
                ctx.saveGState()
                applyImageSpace(t, deviceScale: deviceScale, to: ctx)
                AnnotationRenderer.draw(doc, in: ctx, excluding: excluding, backingScale: deviceScale)
                ctx.restoreGState()
            }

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

    /// View points → image pixels for `t`, clipped to the visible image. Crisp when each image pixel covers
    /// whole device pixels; smooth at any other zoom.
    private func applyImageSpace(_ t: CanvasTransform, deviceScale: CGFloat, to ctx: CGContext) {
        ctx.translateBy(x: t.offset.x, y: t.offset.y)
        ctx.scaleBy(x: t.zoom, y: t.zoom)
        ctx.clip(to: state.visibleImageRect)
        ctx.interpolationQuality = CanvasInterpolation.quality(zoom: t.zoom, backingScale: deviceScale)
    }

    /// A drag drawn cheaply: the document without the dragged shape and the shapes above it is rendered once
    /// into a snapshot of the visible area (`DragSnapshotRenderer`: device resolution, the window's colour
    /// space, the canvas background); each redraw draws that snapshot, then the dragged shape and the shapes
    /// above it (`GestureLayers`, pixel-for-pixel a full redraw). The snapshot is rebuilt when the zoom, scroll
    /// position, crop, document, screen or appearance changes (once the change holds for two frames), and
    /// dropped when the drag ends. Returns false (draw everything) when not dragging, while a text edit is
    /// open, when a pixelate region is drawn or dragged, when AppKit asks for more than the visible area,
    /// when the visible area isn't on whole device pixels, or while there is no snapshot yet.
    private func drawDragLayered(in ctx: CGContext, dirtyRect: NSRect, transform t: CanvasTransform,
                                 deviceScale: CGFloat) -> Bool {
        guard textEditor == nil, let gesture else { return false }
        let editedID: UUID?
        let live: [Annotation]
        var previewIsPixelate = false
        switch gesture {
        case .drawing(let session):
            editedID = nil
            live = session.preview.map { [$0] } ?? []
            previewIsPixelate = session.tool == .pixelate
        case .moving(_, _, let current), .resizing(_, _, let current):
            editedID = current.id
            live = [current]
        case .cropping:
            editedID = nil
            live = []
        }
        let doc = state.document
        guard let plan = GestureLayers.plan(annotations: doc.annotations, editedID: editedID,
                                            previewIsPixelate: previewIsPixelate) else { return false }
        let rect = NSIntegralRect(visibleRect.intersection(bounds))
        guard !rect.isEmpty, rect.contains(dirtyRect), Self.isOnDevicePixels(rect, in: ctx) else { return false }
        let space = window?.colorSpace?.cgColorSpace.flatMap { $0.model == .rgb ? $0 : nil }
            ?? CGColorSpace(name: CGColorSpace.displayP3)!
        let key = DragCache.Key(annotations: doc.annotations, excluding: plan.snapshotExcluding,
                                visibleImageRect: state.visibleImageRect, transform: t, rect: rect,
                                deviceScale: deviceScale, colorSpace: space, appearance: effectiveAppearance.name)
        if dragSnapshot?.key != key {
            dragSnapshot = nil
            guard pendingSnapshotKey == key else {
                pendingSnapshotKey = key
                return false
            }
            var background = CGColor(gray: 0.5, alpha: 1)
            effectiveAppearance.performAsCurrentDrawingAppearance {
                background = NSColor.underPageBackgroundColor.cgColor
            }
            guard let image = DragSnapshotRenderer.render(doc, excluding: plan.snapshotExcluding, transform: t,
                                                          visibleImageRect: state.visibleImageRect, rect: rect,
                                                          deviceScale: deviceScale, colorSpace: space,
                                                          background: background) else { return false }
            dragSnapshot = DragCache(key: key, image: image)
        }
        guard let snapshot = dragSnapshot?.image else { return false }

        ctx.saveGState()
        ctx.interpolationQuality = .none  // one snapshot pixel per device pixel
        ctx.translateBy(x: rect.minX, y: rect.maxY)
        ctx.scaleBy(x: 1, y: -1)  // the view is flipped; draw the image upright
        ctx.draw(snapshot, in: CGRect(origin: .zero, size: rect.size))
        ctx.restoreGState()

        ctx.saveGState()
        applyImageSpace(t, deviceScale: deviceScale, to: ctx)
        let above = plan.liveAbove.compactMap { doc.annotation(id: $0) }
        AnnotationRenderer.drawAnnotations(live + above, scale: doc.scale, in: ctx, backingScale: deviceScale)
        ctx.restoreGState()
        return true
    }

    /// Whether `rect` (view points) starts and ends on whole device pixels, so the snapshot's pixels land
    /// exactly on the screen's.
    private static func isOnDevicePixels(_ rect: NSRect, in ctx: CGContext) -> Bool {
        let device = rect.applying(ctx.userSpaceToDeviceSpaceTransform)
        func whole(_ v: CGFloat) -> Bool { abs(v - v.rounded()) < 0.01 }
        return whole(device.minX) && whole(device.minY) && whole(device.width) && whole(device.height)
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
