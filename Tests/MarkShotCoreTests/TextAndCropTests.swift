import CoreGraphics
import Testing

@testable import MarkShotCore

@Suite struct TextAndCropTests {
    private func ann(_ kind: AnnotationKind) -> Annotation {
        Annotation(kind: kind, style: .default)
    }

    // MARK: - Text access

    @Test func textOnlyForTextAndCallout() {
        #expect(ann(.text(origin: .zero, string: "a")).text == "a")
        #expect(ann(.callout(box: .zero, tail: .zero, string: "b")).text == "b")
        #expect(ann(.rect(.zero)).text == nil)
        #expect(ann(.rect(.zero)).textFrame(scale: 1) == nil)
    }

    @Test func textFrameMatchesBounds() {
        let a = ann(.text(origin: CGPoint(x: 10, y: 20), string: "Hello\nWorld"))
        #expect(a.textFrame(scale: 2) == a.bounds(scale: 2))
    }

    @Test func calloutTextFrameIsPaddedFromBoxTopLeft() {
        // Box given with negative size: the frame still starts at the standardized top-left.
        let a = ann(.callout(box: CGRect(x: 200, y: 100, width: -100, height: -50), tail: .zero, string: "Hi"))
        let frame = a.textFrame(scale: 2)
        #expect(frame?.origin == CGPoint(x: 120, y: 70))
        #expect(frame?.size == ann(.text(origin: .zero, string: "Hi")).bounds(scale: 2).size)
    }

    @Test func withTextReplacesString() {
        let a = ann(.text(origin: CGPoint(x: 5, y: 6), string: "old"))
        #expect(a.withText("new", scale: 1).kind == .text(origin: CGPoint(x: 5, y: 6), string: "new"))
        #expect(a.withText("new", scale: 1).id == a.id)
        let r = ann(.rect(CGRect(x: 1, y: 1, width: 2, height: 2)))
        #expect(r.withText("x", scale: 1) == r)
    }

    @Test func calloutGrowsToFitTextButNeverShrinks() {
        let box = CGRect(x: 10, y: 10, width: 40, height: 30)
        let tail = CGPoint(x: 0, y: 100)
        let a = ann(.callout(box: box, tail: tail, string: ""))
        let long = a.withText("A much longer line\nand a second\nand a third", scale: 1)
        guard case .callout(let grown, let t, let s) = long.kind else { Issue.record("kind changed"); return }
        #expect(grown.origin == box.origin)
        #expect(t == tail)
        #expect(s == "A much longer line\nand a second\nand a third")
        let text = long.textFrame(scale: 1)!
        #expect(grown.maxX >= text.maxX + Annotation.calloutPaddingPoints)
        #expect(grown.maxY >= text.maxY + Annotation.calloutPaddingPoints)

        let big = ann(.callout(box: CGRect(x: 0, y: 0, width: 500, height: 300), tail: tail, string: ""))
        guard case .callout(let kept, _, _) = big.withText("x", scale: 1).kind else { return }
        #expect(kept == CGRect(x: 0, y: 0, width: 500, height: 300))
    }

    // MARK: - Crop-aware transform

    @Test func fitRectMapsCropToCenteredView() {
        let crop = CGRect(x: 100, y: 50, width: 400, height: 200)
        let t = CanvasTransform.fit(crop, scale: 2, in: CGSize(width: 200, height: 200))
        #expect(t.zoom == 0.5)
        #expect(t.toView(crop.origin) == CGPoint(x: 0, y: 50))
        #expect(t.toView(CGPoint(x: crop.maxX, y: crop.maxY)) == CGPoint(x: 200, y: 150))
    }

    @Test func fitRectOfWholeImageEqualsFit() {
        let size = CGSize(width: 2000, height: 1000)
        let view = CGSize(width: 800, height: 800)
        #expect(CanvasTransform.fit(CGRect(origin: .zero, size: size), scale: 2, in: view)
            == CanvasTransform.fit(imageSize: size, scale: 2, in: view))
    }

    @Test func fixedShowsRectFromTopLeftOrCentered() {
        let crop = CGRect(x: 100, y: 40, width: 400, height: 200)
        let big = CanvasTransform.fixed(zoom: 1, showing: crop, in: CGSize(width: 300, height: 100))
        #expect(big.toView(crop.origin) == .zero)
        let small = CanvasTransform.fixed(zoom: 0.5, showing: crop, in: CGSize(width: 400, height: 300))
        #expect(small.toView(crop.origin) == CGPoint(x: 100, y: 100))
        #expect(small.toImage(CGPoint(x: 100, y: 100)) == crop.origin)
    }

    // MARK: - Crop rect

    private func cropSession(from a: CGPoint, to b: CGPoint) -> DrawingSession {
        var s = DrawingSession(tool: .crop, style: .default, start: a, imageSize: CGSize(width: 400, height: 300),
                               scale: 1, nextStepNumber: 1)
        s.drag(to: b, constrained: false)
        return s
    }

    @Test func cropRectSnapsToWholePixels() {
        let s = cropSession(from: CGPoint(x: 10.4, y: 20.6), to: CGPoint(x: 100.2, y: 80.5))
        #expect(s.cropRect == CGRect(x: 10, y: 20, width: 91, height: 61))
        #expect(s.finish() == nil)
    }

    @Test func cropRectIsClampedToImage() {
        let s = cropSession(from: CGPoint(x: -50, y: 100), to: CGPoint(x: 200, y: 500))
        #expect(s.cropRect == CGRect(x: 0, y: 100, width: 200, height: 200))
    }

    @Test func tinyOutsideOrFullDragMeansNoCrop() {
        #expect(cropSession(from: CGPoint(x: 10, y: 10), to: CGPoint(x: 12, y: 200)).cropRect == nil)
        #expect(cropSession(from: CGPoint(x: 500, y: 10), to: CGPoint(x: 600, y: 200)).cropRect == nil)
        #expect(cropSession(from: CGPoint(x: -1, y: -1), to: CGPoint(x: 401, y: 301)).cropRect == nil)
    }

    @Test func visibleRectIsCropOrWholeImage() {
        var doc = MarkupDocument(image: TestImage.solid(width: 40, height: 30, r: 255, g: 255, b: 255), scale: 1)
        #expect(doc.visibleRect == CGRect(x: 0, y: 0, width: 40, height: 30))
        doc.cropRect = CGRect(x: 5, y: 5, width: 10, height: 10)
        #expect(doc.visibleRect == CGRect(x: 5, y: 5, width: 10, height: 10))
    }

    // MARK: - Crop click (no real drag)

    @Test func cropClickIsBelowMinimumSize() {
        #expect(cropSession(from: CGPoint(x: 10, y: 10), to: CGPoint(x: 10, y: 10)).isCropClick)
        #expect(cropSession(from: CGPoint(x: 10, y: 10), to: CGPoint(x: 12, y: 13)).isCropClick)
        #expect(cropSession(from: CGPoint(x: 10, y: 10), to: CGPoint(x: 12, y: 200)).isCropClick)  // too thin
        #expect(cropSession(from: CGPoint(x: 500, y: 10), to: CGPoint(x: 600, y: 200)).isCropClick)  // missed the image
    }

    @Test func realCropDragIsNotAClick() {
        #expect(!cropSession(from: CGPoint(x: 10, y: 10), to: CGPoint(x: 100, y: 80)).isCropClick)
        // Covering the whole image is a real drag that means "no crop".
        let full = cropSession(from: CGPoint(x: -1, y: -1), to: CGPoint(x: 401, y: 301))
        #expect(!full.isCropClick)
        #expect(full.cropRect == nil)
    }
}
