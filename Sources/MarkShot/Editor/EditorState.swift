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

    /// Annotations or a crop that have not been copied or saved since they last changed: closing asks first.
    var hasUnsavedWork: Bool { document.hasUnsavedWork }

    /// Bumped after every undo or redo, so views can react to them (not to ordinary edits).
    private(set) var undoRedoCount = 0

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

    /// The tool whose style a colour or width pick updates: the selected annotation's tool, else the current tool.
    private var styleTarget: Tool {
        Tool.styleTarget(selectedKind: selectedAnnotation?.kind, current: tool)
    }

    /// Recolors the selection as one undo step and sets the color for new annotations of its tool
    /// (or of the current tool when nothing is selected).
    func setColor(_ color: PaletteColor) {
        styles.setColor(color, for: styleTarget)
        restyleSelection("Change Color") { $0.color = color }
    }

    /// Applies the stroke width to the selection as one undo step and sets it for new annotations of its tool
    /// (or of the current tool when nothing is selected).
    func setWidth(_ width: StrokeWidth) {
        styles.setWidth(width, for: styleTarget)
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
        undoRedoCount += 1
        registerUndo(restoring: current, actionName: actionName)
    }

    private func registerUndo(restoring snapshot: MarkupDocument, actionName: String) {
        undoManager.registerUndo(withTarget: self) { state in
            state.restore(snapshot, actionName: actionName)
        }
        undoManager.setActionName(actionName)
    }
}
