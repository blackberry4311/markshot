import AppKit
import MarkShotCore

/// The borderless window of one floating thumbnail. It never becomes key or main and doesn't activate MarkShot
/// when clicked, so the app the user is typing in keeps focus; it shows on every Space and over full-screen apps.
final class ThumbnailPanel: NSPanel {
    init(view: ThumbnailView, size: CGSize) {
        super.init(contentRect: NSRect(origin: .zero, size: size),
                   styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        isFloatingPanel = true
        level = .statusBar
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        hidesOnDeactivate = false
        isOpaque = false
        backgroundColor = .clear
        hasShadow = true
        isReleasedWhenClosed = false
        animationBehavior = .none
        isMovable = false  // the controller moves it (slide-in, stacking, swipe)
        contentView = view
    }

    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}

/// The capture scaled to fit, with rounded corners; an × at the top-left while the mouse is over it.
/// Reports gestures to its owner: a click (mouse up without moving past the slop), hover changes, a rightward
/// swipe (`ThumbnailGesture.swipe`, its horizontal distance so far and on release), a drag in any other
/// direction (`onDragOut`, called once with the drag event that decided it) and a right-click or Control-click
/// (`onContextMenu`). It is the source of its drag-out session, reporting how it ended through `onDragEnded`.
final class ThumbnailView: NSView, NSDraggingSource {
    var onClick: (() -> Void)?
    var onClose: (() -> Void)?
    var onHover: ((Bool) -> Void)?
    /// The swipe's horizontal distance (points, rightward positive) while dragging.
    var onSwipeMoved: ((CGFloat) -> Void)?
    /// The swipe's horizontal distance when the mouse went up.
    var onSwipeEnded: ((CGFloat) -> Void)?
    /// A drag classified as `.dragOut`: the hook for starting a dragging session (`beginDraggingSession(with:
    /// event:source:)` with this event). Nothing happens on mouse up after a drag-out.
    var onDragOut: ((NSEvent) -> Void)?
    /// The drag-out session ended: the operation the destination performed, `[]` if the drag was cancelled.
    var onDragEnded: ((NSDragOperation) -> Void)?
    /// A right-click or Control-click: the hook for popping up the context menu with this event.
    var onContextMenu: ((NSEvent) -> Void)?

    private static let cornerRadius: CGFloat = 8

    private let imageLayer = CALayer()
    private let closeButton = ThumbnailCloseButton()
    private var trackingArea: NSTrackingArea?
    private var isHovered = false
    /// Mouse-down location in screen coordinates (the panel itself moves during a swipe).
    private var dragStart: NSPoint?
    private var gesture: ThumbnailGesture = .undecided

    init(image: CGImage, size: CGSize) {
        super.init(frame: NSRect(origin: .zero, size: size))
        wantsLayer = true
        layer?.backgroundColor = NSColor.clear.cgColor

        imageLayer.frame = bounds
        imageLayer.contents = image
        imageLayer.contentsGravity = .resize  // `size` already has the image's aspect
        imageLayer.cornerRadius = Self.cornerRadius
        imageLayer.cornerCurve = .continuous
        imageLayer.masksToBounds = true
        imageLayer.borderWidth = 1
        imageLayer.borderColor = NSColor.white.withAlphaComponent(0.35).cgColor
        imageLayer.autoresizingMask = [.layerWidthSizable, .layerHeightSizable]
        layer?.addSublayer(imageLayer)

        closeButton.target = self
        closeButton.action = #selector(closeClicked)
        closeButton.isHidden = true
        let side = ThumbnailCloseButton.side
        closeButton.frame = NSRect(x: 4, y: size.height - side - 4, width: side, height: side)
        closeButton.autoresizingMask = [.maxXMargin, .minYMargin]
        addSubview(closeButton)

        setAccessibilityElement(true)
        setAccessibilityRole(.image)
        setAccessibilityLabel("Screenshot thumbnail")
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("not used") }

    override var isFlipped: Bool { false }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    // MARK: - Hover

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let trackingArea { removeTrackingArea(trackingArea) }
        // `.activeAlways`: MarkShot is normally not the active app while a thumbnail shows.
        let area = NSTrackingArea(rect: .zero, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect],
                                  owner: self, userInfo: nil)
        addTrackingArea(area)
        trackingArea = area
    }

    override func mouseEntered(with event: NSEvent) { setHovered(true) }
    override func mouseExited(with event: NSEvent) { setHovered(false) }

    /// After the panel moved without the mouse moving: sets the hover state from where the pointer is, and
    /// re-adds the tracking area so its next event is relative to that state (an area added with the pointer
    /// inside reports the exit first).
    func syncHover() {
        guard let window else { return }
        updateTrackingAreas()
        setHovered(NSMouseInRect(NSEvent.mouseLocation, window.frame, false))
    }

    private func setHovered(_ hovered: Bool) {
        closeButton.isHidden = !hovered
        guard hovered != isHovered else { return }
        isHovered = hovered
        onHover?(hovered)
    }

    @objc private func closeClicked() { onClose?() }

    // MARK: - Click, swipe, drag-out

    override func mouseDown(with event: NSEvent) {
        gesture = .undecided
        if event.modifierFlags.contains(.control) {
            dragStart = nil  // no click, swipe or drag-out follows
            onContextMenu?(event)
            return
        }
        dragStart = NSEvent.mouseLocation
    }

    override func rightMouseDown(with event: NSEvent) {
        dragStart = nil
        gesture = .undecided
        onContextMenu?(event)
    }

    override func mouseDragged(with event: NSEvent) {
        guard let start = dragStart else { return }
        let now = NSEvent.mouseLocation
        let dx = now.x - start.x, dy = now.y - start.y
        if gesture == .undecided {
            gesture = ThumbnailGesture.classify(dx: dx, dy: dy)
            if gesture == .dragOut { onDragOut?(event) }
        }
        if gesture == .swipe { onSwipeMoved?(dx) }
    }

    override func mouseUp(with event: NSEvent) {
        defer {
            dragStart = nil
            gesture = .undecided
        }
        guard let start = dragStart else { return }
        switch gesture {
        case .undecided: onClick?()
        case .swipe: onSwipeEnded?(NSEvent.mouseLocation.x - start.x)
        case .dragOut: break
        }
    }

    // MARK: - NSDraggingSource

    func draggingSession(_ session: NSDraggingSession,
                         sourceOperationMaskFor context: NSDraggingContext) -> NSDragOperation {
        .copy
    }

    func draggingSession(_ session: NSDraggingSession, endedAt screenPoint: NSPoint, operation: NSDragOperation) {
        // The session took over the mouse, so no `mouseUp` reset the gesture.
        dragStart = nil
        gesture = .undecided
        onDragEnded?(operation)
    }
}

/// The × shown on hover: a dark circle with a white cross. Takes the first click although its window is never
/// key.
private final class ThumbnailCloseButton: NSButton {
    static let side: CGFloat = 20

    init() {
        super.init(frame: NSRect(x: 0, y: 0, width: Self.side, height: Self.side))
        isBordered = false
        imagePosition = .imageOnly
        imageScaling = .scaleProportionallyUpOrDown
        let config = NSImage.SymbolConfiguration(pointSize: Self.side - 2, weight: .semibold)
            .applying(.init(paletteColors: [.white, NSColor.black.withAlphaComponent(0.65)]))
        image = NSImage(systemSymbolName: "xmark.circle.fill", accessibilityDescription: "Close")?
            .withSymbolConfiguration(config)
        setAccessibilityLabel("Close thumbnail")
        toolTip = "Close"
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("not used") }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}
