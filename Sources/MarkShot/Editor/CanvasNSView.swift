import AppKit
import Observation
import MarkShotCore

/// Displays the document plus the in-progress gesture and the selection. Flipped so view space is
/// y-down like image space; all mapping goes through `transform` (`CanvasTransform`).
/// Mouse and keyboard handling live in `CanvasNSView+Input.swift`.
@MainActor
final class CanvasNSView: NSView {
    /// A mouse gesture in progress. Move/resize keep the annotation as it was at mouse-down and derive
    /// `current` from it on every drag; nothing reaches the document until mouse-up.
    enum Gesture {
        case drawing(DrawingSession)
        case moving(original: Annotation, start: CGPoint, current: Annotation)
        case resizing(original: Annotation, handle: Handle, current: Annotation)
    }

    static let handleSize: CGFloat = 8
    /// Click tolerance for selecting, in view points.
    static let hitTolerance: CGFloat = 6

    var state: EditorState {
        didSet { needsDisplay = true }
    }

    var gesture: Gesture? {
        didSet { needsDisplay = true }
    }

    init(state: EditorState) {
        self.state = state
        super.init(frame: .zero)
        observeTool()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override var isFlipped: Bool { true }
    override var isOpaque: Bool { true }

    /// Image pixels → view points for the current zoom; the image is centered when smaller than the view.
    var transform: CanvasTransform {
        let doc = state.document
        switch state.zoom {
        case .fit:
            return .fit(imageSize: doc.imageSize, scale: doc.scale, in: bounds.size)
        case .fixed(let zoom):
            let size = CGSize(width: doc.imageSize.width * zoom, height: doc.imageSize.height * zoom)
            return CanvasTransform(zoom: zoom, offset: CGPoint(x: max(0, (bounds.width - size.width) / 2),
                                                               y: max(0, (bounds.height - size.height) / 2)))
        }
    }

    /// The document as it should look right now: the gesture's preview or transient edit applied
    /// to a copy. `state.document` itself is untouched until the gesture commits.
    private var displayDocument: MarkupDocument {
        var doc = state.document
        switch gesture {
        case .drawing(let session):
            if let preview = session.preview { doc.add(preview) }
        case .moving(_, _, let current), .resizing(_, _, let current):
            doc.update(current)
        case nil:
            break
        }
        return doc
    }

    override func draw(_ dirtyRect: NSRect) {
        NSColor.underPageBackgroundColor.setFill()
        dirtyRect.fill()
        guard let ctx = NSGraphicsContext.current?.cgContext else { return }

        // Reading state inside the tracking closure redraws the view whenever that state changes.
        withObservationTracking {
            let t = transform
            let doc = displayDocument
            ctx.saveGState()
            ctx.translateBy(x: t.offset.x, y: t.offset.y)
            ctx.scaleBy(x: t.zoom, y: t.zoom)
            // Show pixels crisply when magnified; smooth when reduced.
            let devicePerPixel = abs(ctx.userSpaceToDeviceSpaceTransform.a)
            ctx.interpolationQuality = devicePerPixel >= 1 ? .none : .high
            AnnotationRenderer.draw(doc, in: ctx)
            ctx.restoreGState()

            if let id = state.selection, let selected = doc.annotation(id: id) {
                drawSelection(selected, scale: doc.scale, transform: t)
            }
        } onChange: { [weak self] in
            Task { @MainActor in self?.needsDisplay = true }
        }
    }

    /// Dashed bounds outline plus square handles, in view points.
    private func drawSelection(_ a: Annotation, scale: CGFloat, transform t: CanvasTransform) {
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

    /// Switching tools updates the cursor and abandons any gesture of the previous tool.
    private func observeTool() {
        withObservationTracking {
            _ = state.tool
        } onChange: { [weak self] in
            Task { @MainActor in
                guard let self else { return }
                self.gesture = nil
                self.window?.invalidateCursorRects(for: self)
                self.observeTool()
            }
        }
    }
}
