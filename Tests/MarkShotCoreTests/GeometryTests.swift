import CoreGraphics
import Foundation
import Testing

@testable import MarkShotCore

@Suite struct GeometryTests {
    private func ann(_ kind: AnnotationKind) -> Annotation {
        Annotation(kind: kind, style: .default)
    }

    @Test func fitDownscalesLargeImage() {
        let t = CanvasTransform.fit(
            imageSize: CGSize(width: 2000, height: 1000), scale: 2,
            in: CGSize(width: 800, height: 800))
        #expect(t.zoom == 0.4)
        #expect(t.toView(.zero) == CGPoint(x: 0, y: 200))
    }

    @Test func fitNeverExceedsActualSize() {
        let t = CanvasTransform.fit(
            imageSize: CGSize(width: 400, height: 300), scale: 2,
            in: CGSize(width: 800, height: 800))
        #expect(t.zoom == 0.5)
    }

    @Test func roundTrip() {
        let t = CanvasTransform(zoom: 0.37, offset: CGPoint(x: 12.5, y: -40))
        let p = CGPoint(x: 123.4, y: 567.8)
        let q = t.toImage(t.toView(p))
        #expect(abs(q.x - p.x) < 0.001)
        #expect(abs(q.y - p.y) < 0.001)
    }

    @Test func arrowHit() {
        let a = ann(.arrow(start: .zero, end: CGPoint(x: 100, y: 0)))
        #expect(a.hitTest(CGPoint(x: 50, y: 3), tolerance: 4, scale: 1))
        #expect(!a.hitTest(CGPoint(x: 50, y: 20), tolerance: 4, scale: 1))
    }

    @Test func rectHitInside() {
        let a = ann(.rect(CGRect(x: 10, y: 10, width: 50, height: 50)))
        #expect(a.hitTest(CGPoint(x: 30, y: 30), tolerance: 0, scale: 1))
    }

    @Test func topmostWinsOnOverlap() {
        var doc = MarkupDocument(image: TestImage.solid(width: 200, height: 200, r: 0, g: 0, b: 0), scale: 1)
        let first = ann(.rect(CGRect(x: 10, y: 10, width: 80, height: 80)))
        let second = ann(.rect(CGRect(x: 40, y: 40, width: 80, height: 80)))
        doc.add(first)
        doc.add(second)
        #expect(doc.topmostAnnotation(at: CGPoint(x: 60, y: 60), tolerance: 0) == second.id)
        #expect(doc.topmostAnnotation(at: CGPoint(x: 15, y: 15), tolerance: 0) == first.id)
        #expect(doc.topmostAnnotation(at: CGPoint(x: 190, y: 190), tolerance: 0) == nil)
    }

    @Test func movedShiftsAllPoints() {
        let a = ann(.callout(box: CGRect(x: 10, y: 10, width: 40, height: 20), tail: CGPoint(x: 5, y: 60), string: "hi"))
        let m = a.moved(by: CGVector(dx: 5, dy: 5))
        #expect(m.id == a.id)
        guard case .callout(let box, let tail, let s) = m.kind else { Issue.record("kind changed"); return }
        #expect(box == CGRect(x: 15, y: 15, width: 40, height: 20))
        #expect(tail == CGPoint(x: 10, y: 65))
        #expect(s == "hi")
    }

    @Test func resizePastCornerNormalizes() {
        let a = ann(.rect(CGRect(x: 10, y: 10, width: 40, height: 40)))
        let r = a.resized(.bottomRight, to: .zero)
        #expect(r.kind == .rect(CGRect(x: 0, y: 0, width: 10, height: 10)))
    }

    @Test func stepBoundsScale() {
        let a = ann(.step(center: CGPoint(x: 100, y: 100), number: 1))
        let b = a.bounds(scale: 2)
        #expect(b.width == 56)
        #expect(b.midX == 100 && b.midY == 100)
    }

    @Test func textBoundsMeasured() {
        let one = ann(.text(origin: CGPoint(x: 10, y: 20), string: "Hello"))
        let two = ann(.text(origin: CGPoint(x: 10, y: 20), string: "Hello\nWorld"))
        let empty = ann(.text(origin: CGPoint(x: 10, y: 20), string: ""))
        let b1 = one.bounds(scale: 1), b2 = two.bounds(scale: 1), b0 = empty.bounds(scale: 1)
        #expect(b1.origin == CGPoint(x: 10, y: 20))
        #expect(b1.width > 10 && b1.height > 10)
        #expect(abs(b2.height - 2 * b1.height) < 0.5)
        #expect(b0.height == b1.height && b0.width > 0)
        #expect(one.bounds(scale: 2).width > b1.width * 1.9)
    }

    @Test func calloutBoundsIncludeTail() {
        let a = ann(.callout(box: CGRect(x: 10, y: 10, width: 40, height: 20), tail: CGPoint(x: 5, y: 60), string: "x"))
        let b = a.bounds(scale: 1)
        #expect(b == CGRect(x: 5, y: 10, width: 45, height: 50))
    }

    @Test func handlesPerKind() {
        #expect(ann(.line(start: .zero, end: CGPoint(x: 5, y: 5))).handles(scale: 1).keys.count == 2)
        #expect(ann(.rect(CGRect(x: 0, y: 0, width: 5, height: 5))).handles(scale: 1).keys.count == 4)
        #expect(ann(.callout(box: CGRect(x: 0, y: 0, width: 5, height: 5), tail: .zero, string: "")).handles(scale: 1).keys.count == 5)
        #expect(ann(.step(center: .zero, number: 1)).handles(scale: 1).isEmpty)
        #expect(ann(.text(origin: .zero, string: "a")).handles(scale: 1).isEmpty)
    }

    @Test func resizeEndpointsAndTail() {
        let l = ann(.line(start: .zero, end: CGPoint(x: 10, y: 0))).resized(.end, to: CGPoint(x: 3, y: 4))
        #expect(l.kind == .line(start: .zero, end: CGPoint(x: 3, y: 4)))
        let c = ann(.callout(box: CGRect(x: 0, y: 0, width: 10, height: 10), tail: .zero, string: "s"))
            .resized(.tail, to: CGPoint(x: 7, y: 7))
        #expect(c.kind == .callout(box: CGRect(x: 0, y: 0, width: 10, height: 10), tail: CGPoint(x: 7, y: 7), string: "s"))
    }

    @Test func handleAtPicksCornerWithinTolerance() {
        let a = ann(.rect(CGRect(x: 10, y: 10, width: 40, height: 40)))
        #expect(a.handle(at: CGPoint(x: 52, y: 48), tolerance: 3, scale: 1) == .bottomRight)
        #expect(a.handle(at: CGPoint(x: 10, y: 10), tolerance: 3, scale: 1) == .topLeft)
        #expect(a.handle(at: CGPoint(x: 30, y: 30), tolerance: 3, scale: 1) == nil)
        #expect(a.handle(at: CGPoint(x: 54, y: 50), tolerance: 3, scale: 1) == nil)
    }

    @Test func handleAtPrefersNearestWhenOverlapping() {
        let a = ann(.line(start: .zero, end: CGPoint(x: 4, y: 0)))
        #expect(a.handle(at: CGPoint(x: 3, y: 0), tolerance: 6, scale: 1) == .end)
        #expect(a.handle(at: CGPoint(x: 1, y: 0), tolerance: 6, scale: 1) == .start)
    }

    @Test func handleAtNoneForStep() {
        let a = ann(.step(center: CGPoint(x: 20, y: 20), number: 1))
        #expect(a.handle(at: CGPoint(x: 20, y: 20), tolerance: 10, scale: 1) == nil)
    }

    @Test func handleAtIgnoresHandlesOutsideVisibleRect() {
        let a = ann(.rect(CGRect(x: 10, y: 10, width: 40, height: 40)))
        let visible = CGRect(x: 0, y: 0, width: 30, height: 60)  // cuts off the right-hand corners
        #expect(a.handle(at: CGPoint(x: 50, y: 50), tolerance: 3, scale: 1, within: visible) == nil)
        #expect(a.handle(at: CGPoint(x: 10, y: 50), tolerance: 3, scale: 1, within: visible) == .bottomLeft)
        // A handle exactly on the visible edge still counts.
        let edge = CGRect(x: 10, y: 10, width: 40, height: 40)
        #expect(a.handle(at: CGPoint(x: 50, y: 50), tolerance: 3, scale: 1, within: edge) == .bottomRight)
    }

    @Test func handleAtWithinPicksNearestVisibleHandle() {
        // Both endpoints are within tolerance; the nearer one is outside, so the visible one wins.
        let a = ann(.line(start: .zero, end: CGPoint(x: 4, y: 0)))
        let visible = CGRect(x: -10, y: -10, width: 12, height: 20)  // contains start (0,0), not end (4,0)
        #expect(a.handle(at: CGPoint(x: 3, y: 0), tolerance: 6, scale: 1, within: visible) == .start)
    }

    // MARK: - Stroke

    private var lStroke: Annotation {
        Annotation(kind: .stroke(points: [CGPoint(x: 0, y: 0), CGPoint(x: 100, y: 0), CGPoint(x: 100, y: 100)]),
                   style: AnnotationStyle(color: .red, width: .medium, fontSize: 18))
    }

    @Test func strokeHitTestFollowsPath() {
        let a = lStroke
        #expect(a.hitTest(CGPoint(x: 50, y: 1), tolerance: 4, scale: 1))
        #expect(!a.hitTest(CGPoint(x: 50, y: 50), tolerance: 4, scale: 1))
        #expect(a.hitTest(CGPoint(x: 100, y: 60), tolerance: 4, scale: 1))
        // The drawn curve cuts the corner: (87.5, 12.5) is on the ink but far from both polyline segments.
        #expect(a.hitTest(CGPoint(x: 87.5, y: 12.5), tolerance: 0, scale: 1))
    }

    private var dot: Annotation {
        Annotation(kind: .stroke(points: [CGPoint(x: 50, y: 50)]),
                   style: AnnotationStyle(color: .red, width: .medium, fontSize: 18))
    }

    @Test func strokeDotHitTest() {
        let reach = 4 + StrokeWidth.medium.points / 2
        #expect(dot.hitTest(CGPoint(x: 50 + reach - 0.5, y: 50), tolerance: 4, scale: 1))
        #expect(!dot.hitTest(CGPoint(x: 50 + reach + 0.5, y: 50), tolerance: 4, scale: 1))
    }

    @Test func strokeDotBoundsAreInsetPoint() {
        let half = StrokeWidth.medium.points * 2 / 2
        #expect(dot.bounds(scale: 2) == CGRect(x: 50 - half, y: 50 - half, width: 2 * half, height: 2 * half))
    }

    @Test func strokeMovedMovesEveryPoint() {
        let moved = lStroke.moved(by: CGVector(dx: 5, dy: -3))
        #expect(moved.kind == .stroke(points: [CGPoint(x: 5, y: -3), CGPoint(x: 105, y: -3), CGPoint(x: 105, y: 97)]))
    }

    @Test func strokeHasNoHandles() {
        let a = lStroke
        #expect(a.handles(scale: 1).isEmpty)
        #expect(a.resized(.start, to: CGPoint(x: 9, y: 9)) == a)
    }

    @Test func strokeBoundsIncludeHalfWidth() {
        let a = lStroke
        let half = StrokeWidth.medium.points / 2
        #expect(a.bounds(scale: 1) == CGRect(x: -half, y: -half, width: 100 + 2 * half, height: 100 + 2 * half))
    }
}
