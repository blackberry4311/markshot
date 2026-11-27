import AppKit
import MarkShotCore

/// Inline editing of text and callout annotations. Nothing reaches the document until the edit commits:
/// a new annotation is added by one "Add Text"/"Add Callout" step only if its text is non-empty; an
/// existing one is updated ("Edit Text", only if it changed) or, when emptied, removed ("Delete Text").
extension CanvasNSView {
    var isEditingText: Bool { textEditor != nil }

    /// The annotation being edited with the text typed so far (a callout box grown to fit it).
    /// A new draft follows the text/callout tools' (shared) style, so picking a color while typing recolors it; an existing
    /// annotation is read from the document, so toolbar restyles of it are kept. Nil when not editing.
    var editedAnnotation: Annotation? {
        guard let editor = textEditor else { return nil }
        var base: Annotation
        if editor.isNew {
            base = editor.original
            base.style = state.styles.style(for: .text)  // text and callout share a style
        } else {
            guard let current = state.document.annotation(id: editor.original.id) else { return nil }
            base = current
        }
        return base.withText(editor.string, scale: state.document.scale)
    }

    /// Opens the inline editor on `annotation` (a text or callout). Any edit already open is committed first.
    func beginTextEdit(_ annotation: Annotation, isNew: Bool) {
        commitTextEdit()
        gesture = nil
        let editor = InlineTextEditor(annotation: annotation, isNew: isNew)
        editor.onCommit = { [weak self] in self?.commitTextEdit() }
        editor.onTextChange = { [weak self] in self?.syncTextEditor() }
        editor.onUndoRedo = { [weak self] redo in
            guard let self else { return }
            self.commitTextEdit()
            let undo = self.state.undoManager
            if redo { if undo.canRedo { undo.redo() } } else if undo.canUndo { undo.undo() }
        }
        state.selection = isNew ? nil : annotation.id
        textEditor = editor
        editor.install(in: self)
        syncTextEditor()
    }

    /// Ends the edit (if any) and records it in the document as described on the extension.
    func commitTextEdit() {
        guard let editor = textEditor else { return }
        let edited = editedAnnotation
        textEditor = nil
        window?.makeFirstResponder(self)
        editor.remove()
        guard let edited else { return }  // the annotation left the document meanwhile

        let isEmpty = editor.string.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        if editor.isNew {
            guard !isEmpty else { return }
            let title = { if case .callout = edited.kind { return Tool.callout.title } else { return Tool.text.title } }()
            state.apply("Add \(title)") { $0.add(edited) }
            state.selection = edited.id
        } else if isEmpty {
            state.apply("Delete Text") { $0.remove(id: edited.id) }
            state.selection = nil
        } else {
            // Unchanged text: no "Edit Text" step, and a copied document stays clean.
            if edited != state.document.annotation(id: edited.id) {
                state.apply("Edit Text") { $0.update(edited) }
            }
            state.selection = edited.id
        }
    }

    /// Re-lays out the editor for the current text, style, zoom and crop, and redraws.
    func syncTextEditor() {
        guard let editor = textEditor, let edited = editedAnnotation else { return }
        editor.layout(for: edited, scale: state.document.scale, transform: transform)
        needsDisplay = true
    }

    /// Topmost text or callout annotation under `p` (image pixels), if any.
    func textAnnotation(at p: CGPoint) -> Annotation? {
        let doc = state.document
        let tolerance = Self.hitTolerance / transform.zoom
        return doc.annotations.last { $0.text != nil && $0.hitTest(p, tolerance: tolerance, scale: doc.scale) }
    }
}
