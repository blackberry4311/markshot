import Testing
import CoreGraphics
import Foundation
@testable import MarkShotCore

struct MarkupDocumentTests {
    private func makeDoc() -> MarkupDocument {
        MarkupDocument(image: TestImage.solid(width: 200, height: 100, r: 255, g: 255, b: 255), scale: 2)
    }

    private func step(_ n: Int = 0) -> Annotation {
        Annotation(kind: .step(center: CGPoint(x: 10, y: 10), number: n), style: .default)
    }

    private func stepNumbers(_ doc: MarkupDocument) -> [Int] {
        doc.annotations.compactMap { if case .step(_, let n) = $0.kind { return n } else { return nil } }
    }

    @Test func newDocumentIsClean() {
        let doc = makeDoc()
        #expect(!doc.isDirty)
        #expect(doc.imageSize == CGSize(width: 200, height: 100))
    }

    @Test func addMarksDirtyAndMarkExportedClears() {
        var doc = makeDoc()
        doc.add(Annotation(kind: .rect(CGRect(x: 0, y: 0, width: 5, height: 5)), style: .default))
        #expect(doc.isDirty)
        doc.markExported()
        #expect(!doc.isDirty)
    }

    @Test func updateReplacesById() {
        var doc = makeDoc()
        var a = Annotation(kind: .rect(CGRect(x: 0, y: 0, width: 5, height: 5)), style: .default)
        doc.add(a)
        a.style.color = .blue
        doc.update(a)
        #expect(doc.annotation(id: a.id)?.style.color == .blue)
    }

    @Test func stepsRenumberAfterRemoval() {
        var doc = makeDoc()
        let s = [step(), step(), step()]
        s.forEach { doc.add($0) }
        #expect(stepNumbers(doc) == [1, 2, 3])
        doc.remove(id: s[1].id)
        #expect(stepNumbers(doc) == [1, 2])
    }

    @Test func reinsertedStepRenumbers() {
        var doc = makeDoc()
        let s = [step(), step(), step()]
        s.forEach { doc.add($0) }
        let before = doc
        doc.remove(id: s[1].id)
        doc = before
        #expect(stepNumbers(doc) == [1, 2, 3])
    }

    @Test func nextStepNumberCountsSteps() {
        var doc = makeDoc()
        doc.add(step())
        doc.add(step())
        doc.add(Annotation(kind: .rect(.zero), style: .default))
        #expect(doc.nextStepNumber() == 3)
    }

    // MARK: - Unsaved work (crop counts)

    private let crop = CGRect(x: 10, y: 10, width: 50, height: 40)

    @Test func cropOnlyIsUnsaved() {
        var doc = makeDoc()
        #expect(!doc.hasUnsavedWork)
        doc.cropRect = crop
        #expect(doc.annotations.isEmpty)
        #expect(doc.hasUnsavedWork)
    }

    @Test func exportedCropIsSaved() {
        var doc = makeDoc()
        doc.cropRect = crop
        doc.markExported()
        #expect(!doc.hasUnsavedWork)
    }

    @Test func undoCropAfterExportIsClean() {
        var doc = makeDoc()
        doc.markExported()
        let snapshot = doc
        doc.cropRect = crop
        #expect(doc.hasUnsavedWork)
        doc = snapshot  // what undo restores
        #expect(!doc.hasUnsavedWork)
    }

    @Test func annotationsDirtyStillUnsaved() {
        var doc = makeDoc()
        doc.add(step())
        #expect(doc.hasUnsavedWork)
        doc.markExported()
        #expect(!doc.hasUnsavedWork)
        // Dirty but empty (the only annotation was removed) and uncropped: nothing to lose, as in v0.1.
        doc.remove(id: doc.annotations[0].id)
        #expect(doc.isDirty)
        #expect(!doc.hasUnsavedWork)
    }

    // MARK: - Crop removed after export (v0.3 item 13)

    @Test func removedExportedCropIsUnsaved() {
        var doc = makeDoc()
        doc.cropRect = CGRect(x: 10, y: 10, width: 50, height: 40)
        doc.markExported()
        #expect(!doc.hasUnsavedWork)
        doc.cropRect = nil
        // The exported image was cropped; the uncropped one has not been copied or saved.
        #expect(doc.hasUnsavedWork)
    }

    @Test func undoToExportedStateIsClean() {
        var doc = makeDoc()
        doc.cropRect = CGRect(x: 10, y: 10, width: 50, height: 40)
        doc.markExported()
        let snapshot = doc
        doc.cropRect = nil
        #expect(doc.hasUnsavedWork)
        doc = snapshot  // what undo restores
        #expect(!doc.hasUnsavedWork)
        #expect(doc == snapshot)
    }

    @Test func neverExportedCropRemovedIsClean() {
        var doc = makeDoc()
        doc.cropRect = CGRect(x: 10, y: 10, width: 50, height: 40)
        doc.cropRect = nil
        #expect(doc.isDirty)
        #expect(!doc.hasUnsavedWork)  // as in v0.2: nothing was exported, nothing is lost
    }

    @Test func exportedCropRectRecordsTheExportedCrop() {
        var doc = makeDoc()
        #expect(doc.exportedCropRect == nil)  // never exported
        doc.markExported()
        #expect(doc.exportedCropRect == .some(nil))  // exported uncropped
        let crop = CGRect(x: 1, y: 2, width: 30, height: 40)
        doc.cropRect = crop
        doc.markExported()
        #expect(doc.exportedCropRect == .some(crop))
    }

    @Test func exportedCropRectIsPartOfEquality() {
        // Same image, annotations, crop and dirty flag; only what was last exported differs.
        var a = makeDoc()
        a.cropRect = CGRect(x: 1, y: 2, width: 30, height: 40)
        a.markExported()
        a.cropRect = nil
        var b = MarkupDocument(image: a.image, scale: a.scale)
        b.cropRect = CGRect(x: 5, y: 5, width: 10, height: 10)
        b.markExported()
        b.cropRect = nil
        #expect(a.cropRect == b.cropRect && a.isDirty == b.isDirty && a.annotations == b.annotations)
        #expect(a != b)
        #expect(a.hasUnsavedWork && b.hasUnsavedWork)
    }
}
