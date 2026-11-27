import AppKit
import Carbon.HIToolbox
import MarkShotCore

/// Mouse and keyboard handling for the canvas: drawing, select/move/resize, delete, tool shortcuts.
extension CanvasNSView {
    override var acceptsFirstResponder: Bool { true }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    // MARK: - Mouse

    override func mouseDown(with event: NSEvent) {
        window?.makeFirstResponder(self)
        let p = imagePoint(event)
        switch state.tool {
        case .select:
            beginSelectGesture(at: p)
        case .crop:
            break  // crop interaction arrives in a later task
        default:
            let doc = state.document
            guard imageBounds.contains(p) else { return }
            gesture = .drawing(DrawingSession(tool: state.tool, style: state.style, start: p,
                                              imageSize: doc.imageSize, scale: doc.scale,
                                              nextStepNumber: doc.nextStepNumber()))
        }
    }

    override func mouseDragged(with event: NSEvent) {
        guard let gesture else { return }
        autoscroll(with: event)
        let p = imagePoint(event)
        switch gesture {
        case .drawing(var session):
            session.drag(to: clampedToImage(p), constrained: event.modifierFlags.contains(.shift))
            self.gesture = .drawing(session)
        case .moving(let original, let start, _):
            let delta = CGVector(dx: p.x - start.x, dy: p.y - start.y)
            self.gesture = .moving(original: original, start: start, current: original.moved(by: delta))
        case .resizing(let original, let handle, _):
            self.gesture = .resizing(original: original, handle: handle,
                                     current: original.resized(handle, to: clampedToImage(p)))
        }
    }

    override func mouseUp(with event: NSEvent) {
        guard let gesture else { return }
        self.gesture = nil
        switch gesture {
        case .drawing(let session):
            guard let annotation = session.finish() else { return }  // e.g. a tiny click with a drag tool
            state.apply("Add \(state.tool.title)") { $0.add(annotation) }
            state.selection = annotation.id
        case .moving(let original, _, let current):
            if current != original { state.apply("Move") { $0.update(current) } }
        case .resizing(let original, _, let current):
            if current != original { state.apply("Resize") { $0.update(current) } }
        }
    }

    /// Handle of the selection first, then the topmost annotation under the click; otherwise deselect.
    private func beginSelectGesture(at p: CGPoint) {
        let doc = state.document
        let zoom = transform.zoom
        if let selected = state.selectedAnnotation,
           let handle = selected.handle(at: p, tolerance: (Self.handleSize / 2 + 2) / zoom, scale: doc.scale) {
            gesture = .resizing(original: selected, handle: handle, current: selected)
            return
        }
        guard let id = doc.topmostAnnotation(at: p, tolerance: Self.hitTolerance / zoom),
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

    private var imageBounds: CGRect {
        CGRect(origin: .zero, size: state.document.imageSize)
    }

    private func clampedToImage(_ p: CGPoint) -> CGPoint {
        let size = state.document.imageSize
        return CGPoint(x: min(max(p.x, 0), size.width), y: min(max(p.y, 0), size.height))
    }

    // MARK: - Keyboard

    override func keyDown(with event: NSEvent) {
        let modified = !event.modifierFlags.intersection([.command, .control, .option]).isEmpty
        if !modified {
            switch Int(event.keyCode) {
            case kVK_Delete, kVK_ForwardDelete:
                if gesture == nil { state.deleteSelection() }
                return
            case kVK_Escape:
                gesture = nil
                state.selection = nil
                return
            default:
                // Text editing (a later task) must bypass this while a text field is active.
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
        if gesture == nil { state.deleteSelection() }
    }
}
