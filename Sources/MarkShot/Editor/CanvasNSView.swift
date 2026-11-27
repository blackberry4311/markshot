import AppKit
import Observation
import MarkShotCore

/// Displays the document. Flipped so view space is y-down like image space; all mapping goes
/// through `transform` (`CanvasTransform`).
@MainActor
final class CanvasNSView: NSView {
    var state: EditorState {
        didSet { needsDisplay = true }
    }

    init(state: EditorState) {
        self.state = state
        super.init(frame: .zero)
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

    override func draw(_ dirtyRect: NSRect) {
        NSColor.underPageBackgroundColor.setFill()
        dirtyRect.fill()
        guard let ctx = NSGraphicsContext.current?.cgContext else { return }

        // Reading state inside the tracking closure redraws the view whenever that state changes.
        withObservationTracking {
            let t = transform
            ctx.saveGState()
            ctx.translateBy(x: t.offset.x, y: t.offset.y)
            ctx.scaleBy(x: t.zoom, y: t.zoom)
            // Show pixels crisply when magnified; smooth when reduced.
            let devicePerPixel = abs(ctx.userSpaceToDeviceSpaceTransform.a)
            ctx.interpolationQuality = devicePerPixel >= 1 ? .none : .high
            AnnotationRenderer.draw(state.document, in: ctx)
            ctx.restoreGState()
        } onChange: { [weak self] in
            Task { @MainActor in self?.needsDisplay = true }
        }
    }
}
