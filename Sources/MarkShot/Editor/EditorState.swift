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

    /// The content at the last copy or save; nil if never exported. Not part of undo: undo and redo restore
    /// `document` only, so stepping back to the exported content is clean again.
    private(set) var exportedContent: DocumentContent?
    /// The content last written to a file (⌘S or auto-save); nil if never. Auto-save skips content equal to it.
    private(set) var savedToFileContent: DocumentContent?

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

    /// Annotations or a crop that differ from what was last copied or saved (or, never exported, any at all):
    /// closing asks first. See `UnsavedRule`.
    var hasUnsavedWork: Bool {
        UnsavedRule.isUnsaved(current: DocumentContent(document), exported: exportedContent)
    }

    /// Bumped after every undo or redo, so views can react to them (not to ordinary edits).
    private(set) var undoRedoCount = 0

    /// Records a successful copy or save. Not an undo step: it changes no content.
    func markExported() {
        exportedContent = DocumentContent(document)
    }

    /// Records a successful write to a file (⌘S or auto-save); a file write is also an export.
    func markSavedToFile() {
        savedToFileContent = DocumentContent(document)
        markExported()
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
