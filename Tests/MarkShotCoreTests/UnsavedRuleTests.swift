import Testing
import CoreGraphics
import Foundation
@testable import MarkShotCore

/// v0.4 item 1: unsaved work compares content (annotations and crop) with the content last copied or saved.
/// `MarkupDocument` snapshots stand in for undo and redo, which restore the document only.
struct UnsavedRuleTests {
    private func makeDoc() -> MarkupDocument {
        MarkupDocument(image: TestImage.solid(width: 200, height: 100, r: 255, g: 255, b: 255), scale: 2)
    }

    private func rect() -> Annotation {
        Annotation(kind: .rect(CGRect(x: 0, y: 0, width: 5, height: 5)), style: .default)
    }

    private func arrow() -> Annotation {
        Annotation(kind: .arrow(start: CGPoint(x: 1, y: 1), end: CGPoint(x: 40, y: 30)), style: .default)
    }

    private let crop = CGRect(x: 10, y: 10, width: 50, height: 40)

    private func unsaved(_ doc: MarkupDocument, exported: DocumentContent?) -> Bool {
        UnsavedRule.isUnsaved(current: DocumentContent(doc), exported: exported)
    }

    // MARK: - Brief cases

    @Test func neverExportedEmptyIsClean() {
        let doc = makeDoc()
        #expect(DocumentContent(doc).isEmpty)
        #expect(!unsaved(doc, exported: nil))
    }

    @Test func neverExportedWithAnnotationIsUnsaved() {
        var doc = makeDoc()
        doc.add(rect())
        #expect(!DocumentContent(doc).isEmpty)
        #expect(unsaved(doc, exported: nil))
    }

    /// v0.2 Review Focus: a crop with no annotations is unsaved.
    @Test func neverExportedCropOnlyIsUnsaved() {
        var doc = makeDoc()
        doc.cropRect = crop
        #expect(doc.annotations.isEmpty)
        #expect(!DocumentContent(doc).isEmpty)
        #expect(unsaved(doc, exported: nil))
    }

    @Test func exportedUnchangedIsClean() {
        var doc = makeDoc()
        doc.add(rect())
        doc.cropRect = crop
        let exported = DocumentContent(doc)
        #expect(!unsaved(doc, exported: exported))
    }

    @Test func exportedThenEditedIsUnsaved() {
        var doc = makeDoc()
        doc.add(rect())
        let exported = DocumentContent(doc)
        doc.add(arrow())
        #expect(unsaved(doc, exported: exported))
    }

    /// The v0.3 cautious prompt: undo then redo back to the exported state is clean again.
    @Test func undoRedoBackToExportedIsClean() {
        var doc = makeDoc()
        let first = rect()
        doc.add(first)
        let beforeArrow = doc
        doc.add(arrow())
        let exported = DocumentContent(doc)  // ⌘C with both annotations
        let afterArrow = doc
        doc = beforeArrow  // ⌘Z
        #expect(unsaved(doc, exported: exported))
        doc = afterArrow  // ⇧⌘Z
        #expect(DocumentContent(doc) == exported)
        #expect(!unsaved(doc, exported: exported))
    }

    /// v0.3 Review Focus: an exported crop that is later removed is clean when the content is now empty.
    @Test func emptyContentIsNeverUnsaved() {
        var doc = makeDoc()
        doc.cropRect = crop
        let exported = DocumentContent(doc)
        doc.cropRect = nil
        #expect(DocumentContent(doc).isEmpty)
        #expect(!unsaved(doc, exported: exported))
    }

    /// v0.3 Review Focus: an exported crop that is later removed is unsaved when annotations exist.
    @Test func exportedCropRemovedWithAnnotationsIsUnsaved() {
        var doc = makeDoc()
        doc.add(rect())
        doc.cropRect = crop
        let exported = DocumentContent(doc)
        doc.cropRect = nil
        #expect(unsaved(doc, exported: exported))
    }

    // MARK: - Ported from MarkupDocumentTests (v0.2 / v0.3)

    @Test func exportedCropIsClean() {
        var doc = makeDoc()
        doc.cropRect = crop
        #expect(!unsaved(doc, exported: DocumentContent(doc)))
    }

    /// v0.2 Review Focus: undoing a crop made after export is clean.
    @Test func undoCropAfterExportIsClean() {
        var doc = makeDoc()
        let exported = DocumentContent(doc)  // untouched capture copied
        let snapshot = doc
        doc.cropRect = crop
        #expect(unsaved(doc, exported: exported))
        doc = snapshot  // what undo restores
        #expect(!unsaved(doc, exported: exported))
    }

    /// Same, with annotations: undoing a crop made after export returns to the exported content.
    @Test func undoCropAfterExportWithAnnotationsIsClean() {
        var doc = makeDoc()
        doc.add(rect())
        let exported = DocumentContent(doc)
        let snapshot = doc
        doc.cropRect = crop
        #expect(unsaved(doc, exported: exported))
        doc = snapshot
        #expect(!unsaved(doc, exported: exported))
    }

    /// Undo of the crop removal brings back the exported crop.
    @Test func undoRemovedExportedCropIsClean() {
        var doc = makeDoc()
        doc.add(rect())
        doc.cropRect = crop
        let exported = DocumentContent(doc)
        let snapshot = doc
        doc.cropRect = nil
        #expect(unsaved(doc, exported: exported))
        doc = snapshot
        #expect(!unsaved(doc, exported: exported))
    }

    @Test func exportedThenAllAnnotationsRemovedIsClean() {
        var doc = makeDoc()
        doc.add(rect())
        let exported = DocumentContent(doc)
        doc.remove(id: doc.annotations[0].id)
        #expect(!unsaved(doc, exported: exported))  // nothing left to lose
    }

    @Test func neverExportedCropRemovedIsClean() {
        var doc = makeDoc()
        doc.cropRect = crop
        doc.cropRect = nil
        #expect(!unsaved(doc, exported: nil))
    }

    @Test func contentCapturesAnnotationsAndCrop() {
        var doc = makeDoc()
        doc.add(rect())
        doc.cropRect = crop
        let content = DocumentContent(doc)
        #expect(content.annotations == doc.annotations)
        #expect(content.cropRect == crop)
        #expect(!content.isEmpty)
    }
}
