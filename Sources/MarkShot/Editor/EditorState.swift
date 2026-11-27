import Foundation
import Observation
import MarkShotCore

enum ZoomMode: Equatable {
    /// Fit the image in the view, never above actual size.
    case fit
    /// View points per image pixel (same unit as `CanvasTransform.zoom`).
    case fixed(CGFloat)
}

@MainActor @Observable
final class EditorState {
    var document: MarkupDocument
    var tool: Tool = .select
    /// Styles for new annotations: the highlighter has its own, other tools share one.
    var styles = ToolStyles()
    var selection: UUID?
    var zoom: ZoomMode = .fit

    @ObservationIgnored let undoManager = UndoManager()

    init(document: MarkupDocument) {
        self.document = document
    }

    /// Applies `change` to the document as one undoable step; a change that alters nothing registers no undo.
    func apply(_ actionName: String, _ change: (inout MarkupDocument) -> Void) {
        let before = document
        change(&document)
        guard document != before else { return }
        registerUndo(restoring: before, actionName: actionName)
    }

    /// Image-pixel rect the canvas shows: the whole image while cropping (so the crop can be redone),
    /// otherwise the applied crop or the whole image.
    var visibleImageRect: CGRect {
        tool == .crop ? CGRect(origin: .zero, size: document.imageSize) : document.visibleRect
    }

    /// Annotations that have not been copied or saved since they last changed: closing asks first.
    var hasUnsavedAnnotations: Bool {
        document.isDirty && !document.annotations.isEmpty
    }

    /// Records a copy or save. Not an undo step: it changes no content.
    func markExported() {
        document.markExported()
    }

    var selectedAnnotation: Annotation? {
        selection.flatMap { document.annotation(id: $0) }
    }

    /// What the toolbar's colour and width controls show: the selected annotation's style,
    /// or the style the current tool will draw with when nothing is selected.
    var displayedStyle: AnnotationStyle {
        selectedAnnotation?.style ?? styles.style(for: tool)
    }

    /// Sets the color for the current tool's new annotations and recolors the selection as one undo step.
    func setColor(_ color: PaletteColor) {
        styles.setColor(color, for: tool)
        restyleSelection("Change Color") { $0.color = color }
    }

    /// Sets the stroke width for the current tool's new annotations and applies it to the selection as one undo step.
    func setWidth(_ width: StrokeWidth) {
        styles.setWidth(width, for: tool)
        restyleSelection("Change Width") { $0.width = width }
    }

    func deleteSelection() {
        guard let id = selection else { return }
        apply("Delete") { $0.remove(id: id) }
        selection = nil
    }

    private func restyleSelection(_ actionName: String, _ change: (inout AnnotationStyle) -> Void) {
        guard let original = selectedAnnotation else { return }
        var annotation = original
        change(&annotation.style)
        guard annotation != original else { return }  // same style: no undo step, stays clean after export
        apply(actionName) { $0.update(annotation) }
    }

    private func restore(_ snapshot: MarkupDocument, actionName: String) {
        let current = document
        document = snapshot
        if let id = selection, snapshot.annotation(id: id) == nil { selection = nil }
        registerUndo(restoring: current, actionName: actionName)
    }

    private func registerUndo(restoring snapshot: MarkupDocument, actionName: String) {
        undoManager.registerUndo(withTarget: self) { state in
            state.restore(snapshot, actionName: actionName)
        }
        undoManager.setActionName(actionName)
    }
}
