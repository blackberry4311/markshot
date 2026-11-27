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
    var style: AnnotationStyle = .default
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
