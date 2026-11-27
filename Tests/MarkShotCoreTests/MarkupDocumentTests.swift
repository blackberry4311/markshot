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

    @Test func newDocumentIsEmpty() {
        let doc = makeDoc()
        #expect(DocumentContent(doc).isEmpty)
        #expect(doc.imageSize == CGSize(width: 200, height: 100))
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

    // MARK: - Equality (v0.4: content and image identity only)

    /// Undo skips a change that alters nothing, so equality must not see history: a crop set and removed
    /// again leaves a document equal to the untouched one.
    @Test func equalityIgnoresHistory() {
        let untouched = makeDoc()
        var doc = untouched
        doc.cropRect = CGRect(x: 10, y: 10, width: 50, height: 40)
        #expect(doc != untouched)
        doc.cropRect = nil
        #expect(doc == untouched)
        doc.add(step())
        doc.remove(id: doc.annotations[0].id)
        #expect(doc == untouched)
    }

    @Test func equalityComparesImageIdentity() {
        let a = makeDoc()
        let b = makeDoc()  // same pixels, different image
        #expect(a != b)
        #expect(a == MarkupDocument(image: a.image, scale: a.scale))
    }
}
