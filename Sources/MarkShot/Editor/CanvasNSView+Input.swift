import AppKit
import Carbon.HIToolbox
import MarkShotCore

/// Mouse and keyboard handling for the canvas: drawing, select/move/resize, delete, tool shortcuts,
/// crop (drag, Enter applies, Esc cancels) and opening the inline text editor.
extension CanvasNSView {
    override var acceptsFirstResponder: Bool { true }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    // MARK: - Mouse

    override func mouseDown(with event: NSEvent) {
        // A click outside the text field ends the edit and does nothing else.
        if isEditingText {
            commitTextEdit()
            return
        }
        window?.makeFirstResponder(self)
        let p = imagePoint(event)
        // Double-click (or a click with the Text/Callout tool) on existing text edits it.
        if state.tool != .crop, event.clickCount >= 2 || state.tool == .text || state.tool == .callout,
           visibleBounds.contains(p), let annotation = textAnnotation(at: p) {
            beginTextEdit(annotation, isNew: false)
            return
        }
        switch state.tool {
        case .select:
            beginSelectGesture(at: p)
        case .crop:
            let doc = state.document
            gesture = .cropping(DrawingSession(tool: .crop, style: state.styles.style(for: .crop), start: clampedToVisible(p),
                                               imageSize: doc.imageSize, bounds: visibleBounds, scale: doc.scale,
                                               nextStepNumber: 1))
        default:
            let doc = state.document
            guard visibleBounds.contains(p) else { return }
            gesture = .drawing(DrawingSession(tool: state.tool, style: state.styles.style(for: state.tool), start: p,
                                              imageSize: doc.imageSize, bounds: visibleBounds, scale: doc.scale,
                                              nextStepNumber: doc.nextStepNumber()))
        }
    }

    override func mouseDragged(with event: NSEvent) {
        guard let gesture else { return }
        autoscroll(with: event)
        let p = imagePoint(event)
        switch gesture {
        case .drawing(var session):
            session.drag(to: clampedToVisible(p), constrained: event.modifierFlags.contains(.shift))
            self.gesture = .drawing(session)
        case .cropping(var session):
            session.drag(to: clampedToVisible(p), constrained: false)
            self.gesture = .cropping(session)
        case .moving(let original, let start, _):
            // Always from the mouse-down snapshot, clamped so part of the annotation (for lines, arrows and
            // ellipses, part of the stroke itself) stays on the visible image.
            let scale = state.document.scale
            let delta = MoveClamp.clamp(CGVector(dx: p.x - start.x, dy: p.y - start.y),
                                        annotation: original, within: visibleBounds,
                                        minVisible: Self.minVisibleOnMove * scale, scale: scale)
            self.gesture = .moving(original: original, start: start, current: original.moved(by: delta))
        case .resizing(let original, let handle, _):
            self.gesture = .resizing(original: original, handle: handle,
                                     current: original.resized(handle, to: clampedToVisible(p)))
        }
    }

    override func mouseUp(with event: NSEvent) {
        guard let gesture else { return }
        self.gesture = nil
        switch gesture {
        case .drawing(let session):
            guard let annotation = session.finish() else { return }  // e.g. a tiny click with a drag tool
            if annotation.text != nil {
                beginTextEdit(annotation, isNew: true)  // added to the document only if text is typed
                return
            }
            state.apply("Add \(state.tool.title)") { $0.add(annotation) }
            state.selection = annotation.id
        case .cropping(let session):
            // A click (or a drag too small to count) leaves the pending crop alone; a drag covering the whole
            // image means "no crop". Removing the crop is explicit: ⌫, then Enter.
            if !session.isCropClick { pendingCrop = session.cropRect }
        case .moving(let original, _, let current):
            if current != original { state.apply("Move") { $0.update(current) } }
        case .resizing(let original, _, let current):
            if current != original { state.apply("Resize") { $0.update(current) } }
        }
    }

    /// Abandons an in-progress draw, crop, move or resize drag: its transient state is discarded, nothing
    /// reaches the document or the pending crop, and the canvas redraws. The rest of that drag (further
    /// drags, the mouse-up) is then ignored. Esc does this first; so does the window losing key status,
    /// which may swallow the mouse-up.
    func cancelGesture() {
        gesture = nil  // `didSet` redraws
    }

    /// Handle of the selection first, then the topmost annotation under the click; otherwise deselect.
    private func beginSelectGesture(at p: CGPoint) {
        let doc = state.document
        let zoom = transform.zoom
        // Handles outside the visible area (the crop) are clipped from view and can't be grabbed.
        if let selected = state.selectedAnnotation,
           let handle = selected.handle(at: p, tolerance: (Self.handleSize / 2 + 2) / zoom, scale: doc.scale,
                                        within: visibleBounds) {
            gesture = .resizing(original: selected, handle: handle, current: selected)
            return
        }
        guard visibleBounds.contains(p), let id = doc.topmostAnnotation(at: p, tolerance: Self.hitTolerance / zoom),
              let hit = doc.annotation(id: id) else {
            state.selection = nil
            return
        }
        state.selection = id
        gesture = .moving(original: hit, start: p, current: hit)
    }

    private func imagePoint(_ event: NSEvent) -> CGPoint {
        transform.toImage(convert(event.locationInWindow, from: nil))
    }

    /// What the canvas shows: the crop, or the whole image while cropping or uncropped.
    private var visibleBounds: CGRect { state.visibleImageRect }

    private func clampedToVisible(_ p: CGPoint) -> CGPoint {
        let r = visibleBounds
        return CGPoint(x: min(max(p.x, r.minX), r.maxX), y: min(max(p.y, r.minY), r.maxY))
    }

    // MARK: - Undo / Redo

    /// Edit ▸ Undo / Redo while the canvas is first responder. Same as the window's own handling,
    /// except that nothing happens (and the items are disabled) during a mouse gesture.
    @objc func undo(_ sender: Any?) {
        if !isGestureActive, state.undoManager.canUndo { state.undoManager.undo() }
    }

    @objc func redo(_ sender: Any?) {
        if !isGestureActive, state.undoManager.canRedo { state.undoManager.redo() }
    }

    // MARK: - Keyboard

    override func keyDown(with event: NSEvent) {
        // The text field is first responder while editing; never treat stray keys as canvas commands.
        guard !isEditingText else { return super.keyDown(with: event) }
        let modified = !event.modifierFlags.intersection([.command, .control, .option]).isEmpty
        if !modified {
            switch Int(event.keyCode) {
            case kVK_Delete, kVK_ForwardDelete:
                deleteSelectionOrPendingCrop()
                return
            case kVK_Return, kVK_ANSI_KeypadEnter:
                if state.tool == .crop {
                    applyCrop()
                    return
                }
            case kVK_Escape:
                cancelGesture()
                if state.tool == .crop {
                    state.tool = .select  // leaving the tool discards the pending crop
                } else {
                    state.selection = nil
                }
                return
            default:
                if let key = event.charactersIgnoringModifiers?.first, let tool = Tool(shortcut: key) {
                    state.tool = tool
                    return
                }
            }
        }
        super.keyDown(with: event)
    }

    /// Edit ▸ Delete from the main menu.
    @objc func delete(_ sender: Any?) {
        deleteSelectionOrPendingCrop()
    }

    /// ⌫ deletes the selection; in crop mode it clears the pending crop instead (no outline), which Enter
    /// then applies as "no crop".
    private func deleteSelectionOrPendingCrop() {
        guard gesture == nil else { return }
        if state.tool == .crop {
            pendingCrop = nil
        } else {
            state.deleteSelection()
        }
    }

    // MARK: - Crop

    /// Applies the pending crop (nil removes the crop) as one undo step and returns to Select, which shows
    /// only the cropped area. An unchanged crop adds no undo step.
    private func applyCrop() {
        guard gesture == nil else { return }
        let crop = pendingCrop
        if crop != state.document.cropRect { state.apply("Crop") { $0.cropRect = crop } }
        state.tool = .select
    }
}

extension CanvasNSView: NSMenuItemValidation {
    /// Undo / Redo are disabled during a gesture and titled like the window's own ("Undo Move").
    func validateMenuItem(_ menuItem: NSMenuItem) -> Bool {
        switch menuItem.action {
        case #selector(undo(_:)):
            menuItem.title = state.undoManager.undoMenuItemTitle
            return !isGestureActive && state.undoManager.canUndo
        case #selector(redo(_:)):
            menuItem.title = state.undoManager.redoMenuItemTitle
            return !isGestureActive && state.undoManager.canRedo
        default:
            return true
        }
    }
}
