import CoreGraphics
import Testing

@testable import MarkShotCore

@Suite struct MoveClampTests {
    private let area = CGRect(x: 0, y: 0, width: 100, height: 100)

    private func moved(_ bounds: CGRect, by delta: CGVector) -> CGRect {
        bounds.offsetBy(dx: delta.dx, dy: delta.dy)
    }

    @Test func clampKeepsMinimumVisible() {
        let bounds = CGRect(x: 10, y: 10, width: 40, height: 40)
        let d = MoveClamp.clamp(CGVector(dx: 500, dy: 0), bounds: bounds, within: area, minVisible: 16)
        #expect(moved(bounds, by: d).minX == 84)
        #expect(d.dy == 0)
    }

    @Test func clampNegativeDirection() {
        let bounds = CGRect(x: 10, y: 10, width: 40, height: 40)
        let d = MoveClamp.clamp(CGVector(dx: -500, dy: -500), bounds: bounds, within: area, minVisible: 16)
        #expect(moved(bounds, by: d).maxX == 16)
        #expect(moved(bounds, by: d).maxY == 16)
    }

    @Test func clampSmallAnnotationStaysFullyInside() {
        let bounds = CGRect(x: 50, y: 50, width: 8, height: 8)
        for delta in [CGVector(dx: 500, dy: 500), CGVector(dx: -500, dy: -500), CGVector(dx: 500, dy: -500)] {
            let d = MoveClamp.clamp(delta, bounds: bounds, within: area, minVisible: 16)
            #expect(area.contains(moved(bounds, by: d)))
        }
    }

    @Test func clampAllowsAnnotationLargerThanArea() {
        let bounds = CGRect(x: -100, y: -100, width: 300, height: 300)
        for delta in [CGVector(dx: 50, dy: 0), CGVector(dx: -50, dy: 0)] {
            let d = MoveClamp.clamp(delta, bounds: bounds, within: area, minVisible: 16)
            #expect(d == delta)
            let overlap = moved(bounds, by: d).intersection(area)
            #expect(overlap.width >= 16 && overlap.height >= 16)
        }
    }

    @Test func clampNoOpInside() {
        let bounds = CGRect(x: 10, y: 10, width: 40, height: 40)
        let delta = CGVector(dx: 20, dy: -5)
        #expect(MoveClamp.clamp(delta, bounds: bounds, within: area, minVisible: 16) == delta)
    }

    @Test func clampExactSixteenPixelOverlapBoundary() {
        let bounds = CGRect(x: 10, y: 10, width: 40, height: 40)
        // Right edge: minX may reach 100 - 16 = 84 but not 85.
        let atRight = MoveClamp.clamp(CGVector(dx: 74, dy: 0), bounds: bounds, within: area, minVisible: 16)
        #expect(atRight.dx == 74)
        #expect(moved(bounds, by: atRight).intersection(area).width == 16)
        let pastRight = MoveClamp.clamp(CGVector(dx: 75, dy: 0), bounds: bounds, within: area, minVisible: 16)
        #expect(pastRight.dx == 74)
        // Bottom edge from the other direction: maxY may reach 16 but not 15.
        let atTop = MoveClamp.clamp(CGVector(dx: 0, dy: -34), bounds: bounds, within: area, minVisible: 16)
        #expect(atTop.dy == -34)
        #expect(moved(bounds, by: atTop).maxY == 16)
        let pastTop = MoveClamp.clamp(CGVector(dx: 0, dy: -35), bounds: bounds, within: area, minVisible: 16)
        #expect(pastTop.dy == -34)
    }

    @Test func clampOverlapCappedWhenAreaSmallerThanMinVisible() {
        let small = CGRect(x: 0, y: 0, width: 10, height: 6)
        let bounds = CGRect(x: -5, y: -5, width: 40, height: 40)
        let right = MoveClamp.clamp(CGVector(dx: 500, dy: 500), bounds: bounds, within: small, minVisible: 16)
        let r = moved(bounds, by: right)
        // Required overlap is capped at the area's size (10 × 6), so the whole area stays covered.
        #expect(r.minX == 0)
        #expect(r.minY == 0)
        let left = MoveClamp.clamp(CGVector(dx: -500, dy: -500), bounds: bounds, within: small, minVisible: 16)
        let l = moved(bounds, by: left)
        #expect(l.maxX == 10)
        #expect(l.maxY == 6)
    }

    @Test func clampOutOfRangeBoundsDoNotJump() {
        // Starts fully off the right edge (overlap 0 < 16).
        let bounds = CGRect(x: 150, y: 10, width: 40, height: 40)
        // A move further out is held where it is; it never jumps back in.
        let further = MoveClamp.clamp(CGVector(dx: 30, dy: 0), bounds: bounds, within: area, minVisible: 16)
        #expect(further.dx == 0)
        // A small move back toward the area is taken as is, even though it is still out of range.
        let back = MoveClamp.clamp(CGVector(dx: -20, dy: 0), bounds: bounds, within: area, minVisible: 16)
        #expect(back.dx == -20)
        // A large move back is limited by the opposite edge as usual.
        let farBack = MoveClamp.clamp(CGVector(dx: -500, dy: 0), bounds: bounds, within: area, minVisible: 16)
        #expect(moved(bounds, by: farBack).maxX == 16)
    }

    @Test func clampZeroSizeBounds() {
        // A horizontal line: zero height, so it must stay fully inside vertically (y in 0...100).
        let line = CGRect(x: 20, y: 50, width: 40, height: 0)
        let down = MoveClamp.clamp(CGVector(dx: 0, dy: 500), bounds: line, within: area, minVisible: 16)
        #expect(moved(line, by: down).minY == 100)
        let up = MoveClamp.clamp(CGVector(dx: 0, dy: -500), bounds: line, within: area, minVisible: 16)
        #expect(moved(line, by: up).minY == 0)
        let right = MoveClamp.clamp(CGVector(dx: 500, dy: 0), bounds: line, within: area, minVisible: 16)
        #expect(moved(line, by: right).minX == 84)
        // A point (zero size on both axes) stays inside the area.
        let point = CGRect(x: 50, y: 50, width: 0, height: 0)
        let d = MoveClamp.clamp(CGVector(dx: -500, dy: 500), bounds: point, within: area, minVisible: 16)
        #expect(moved(point, by: d).origin == CGPoint(x: 0, y: 100))
    }

    // MARK: - Per-kind clamp (lines, arrows, ellipses)

    /// Points sampled along a moved segment that fall inside `area`.
    private func insidePoints(_ s: CGPoint, _ e: CGPoint, in area: CGRect, samples: Int = 400) -> [CGPoint] {
        (0...samples).map { i -> CGPoint in
            let t = CGFloat(i) / CGFloat(samples)
            return CGPoint(x: s.x + (e.x - s.x) * t, y: s.y + (e.y - s.y) * t)
        }.filter { area.contains($0) }
    }

    private func endpoints(_ a: Annotation) -> (CGPoint, CGPoint) {
        switch a.kind {
        case .arrow(let s, let e), .line(let s, let e): return (s, e)
        default: fatalError("not a segment")
        }
    }

    @Test func antiDiagonalArrowStaysVisibleAndClickable() {
        // Bottom-left → top-right (y points down), dragged hard toward the bottom-right corner. The box clamp
        // alone would leave only the box's top-left corner on the area, which the segment never passes through.
        let arrow = Annotation(kind: .arrow(start: CGPoint(x: 10, y: 90), end: CGPoint(x: 90, y: 10)), style: .default)
        let d = MoveClamp.clamp(CGVector(dx: 500, dy: 500), annotation: arrow, within: area, minVisible: 16, scale: 1)
        #expect(d.dx > 0 && d.dy > 0)  // it still moved toward the corner
        let moved = arrow.moved(by: d)
        let (s, e) = endpoints(moved)
        let inside = insidePoints(s, e, in: area)
        #expect(!inside.isEmpty)
        // At least ~16 px of the segment is on the area.
        let length = hypot(e.x - s.x, e.y - s.y)
        #expect(CGFloat(inside.count) / 401 * length >= 15)
        if let p = inside.first {
            #expect(moved.hitTest(p, tolerance: 0, scale: 1))
        }
    }

    @Test func antiDiagonalLineSlidesAlongAnEdge() {
        // Dragging straight down past the bottom edge: the line keeps its full horizontal position and only the
        // vertical move is limited, rather than the whole move being held.
        let line = Annotation(kind: .line(start: CGPoint(x: 10, y: 90), end: CGPoint(x: 90, y: 10)), style: .default)
        let d = MoveClamp.clamp(CGVector(dx: 5, dy: 500), annotation: line, within: area, minVisible: 16, scale: 1)
        #expect(d.dx == 5)
        #expect(d.dy > 0)
        let (s, e) = endpoints(line.moved(by: d))
        #expect(!insidePoints(s, e, in: area).isEmpty)
    }

    @Test func diagonalStrokeKeepsInkVisibleWhenDraggedFar() {
        // The box clamp alone would leave the box's empty bottom-left corner on the area while none of the ink is.
        let big = CGRect(x: 0, y: 0, width: 1000, height: 1000)
        let points = [CGPoint(x: 100, y: 100), CGPoint(x: 500, y: 500), CGPoint(x: 900, y: 900)]
        let stroke = Annotation(kind: .stroke(points: points), style: .default)
        let d = MoveClamp.clamp(CGVector(dx: -5000, dy: 5000), annotation: stroke, within: big, minVisible: 16, scale: 1)
        let moved = points.map { CGPoint(x: $0.x + d.dx, y: $0.y + d.dy) }
        let inside = zip(moved, moved.dropFirst()).flatMap { insidePoints($0, $1, in: big) }
        #expect(!inside.isEmpty)
        #expect(MoveClamp.visibleLength(moved, in: big) >= 15)
    }

    @Test func segmentMoveInsideIsUntouched() {
        let line = Annotation(kind: .line(start: CGPoint(x: 10, y: 90), end: CGPoint(x: 90, y: 10)), style: .default)
        let delta = CGVector(dx: 5, dy: -5)
        #expect(MoveClamp.clamp(delta, annotation: line, within: area, minVisible: 16, scale: 1) == delta)
    }

    @Test func segmentClampIsDeterministicFromTheSnapshot() {
        // Further drags past the limit give the same result: no jitter.
        let arrow = Annotation(kind: .arrow(start: CGPoint(x: 10, y: 90), end: CGPoint(x: 90, y: 10)), style: .default)
        let a = MoveClamp.clamp(CGVector(dx: 500, dy: 500), annotation: arrow, within: area, minVisible: 16, scale: 1)
        let b = MoveClamp.clamp(CGVector(dx: 900, dy: 900), annotation: arrow, within: area, minVisible: 16, scale: 1)
        #expect(abs(a.dx - b.dx) < 0.5 && abs(a.dy - b.dy) < 0.5)
    }

    @Test func largeEllipseCurveStaysVisible() {
        // An ellipse bigger than the area, dragged toward the bottom-right: the box clamp alone leaves only the
        // box's corner on the area, where the curve isn't.
        let ellipse = Annotation(kind: .ellipse(CGRect(x: 0, y: 0, width: 400, height: 400)), style: .default)
        let d = MoveClamp.clamp(CGVector(dx: 500, dy: 500), annotation: ellipse, within: area, minVisible: 16, scale: 1)
        guard case .ellipse(let r) = ellipse.moved(by: d).kind else { Issue.record("not an ellipse"); return }
        let curve = (0..<720).map { i -> CGPoint in
            let a = CGFloat(i) / 720 * 2 * .pi
            return CGPoint(x: r.midX + r.width / 2 * cos(a), y: r.midY + r.height / 2 * sin(a))
        }
        let inside = curve.filter { area.contains($0) }
        // 720 samples over a ~1257 px perimeter: ≈1.75 px each, so ≥ 8 samples ≈ 14 px of curve.
        #expect(inside.count >= 8)
    }

    @Test func otherKindsUseTheBoxClamp() {
        let rect = Annotation(kind: .rect(CGRect(x: 10, y: 10, width: 40, height: 40)), style: .default)
        let delta = CGVector(dx: 500, dy: -500)
        #expect(MoveClamp.clamp(delta, annotation: rect, within: area, minVisible: 16, scale: 1)
                == MoveClamp.clamp(delta, bounds: rect.bounds(scale: 1), within: area, minVisible: 16))
    }

    @Test func segmentAlreadyOutOfRangeIsNotPushedFurther() {
        // Only 4 px of this line is on the area (e.g. after a crop); a move further out is held, a move back is taken.
        let line = Annotation(kind: .line(start: CGPoint(x: 96, y: 50), end: CGPoint(x: 150, y: 50)), style: .default)
        let out = MoveClamp.clamp(CGVector(dx: 2, dy: 0), annotation: line, within: area, minVisible: 16, scale: 1)
        #expect(out.dx <= 0)
        let back = MoveClamp.clamp(CGVector(dx: -10, dy: 0), annotation: line, within: area, minVisible: 16, scale: 1)
        #expect(back.dx == -10)
    }

    @Test func underVisibleLineKeepsSliding() {
        // A tall, narrow crop (6 px wide) that shows only 4 px of a thick line, under the 6 px needed.
        // The box clamp lets x drift +2 outward. The drag is mostly down: the vertical part is taken in
        // full and the outward drift is dropped, instead of the whole move snapping back to the start.
        let strip = CGRect(x: 0, y: 0, width: 6, height: 100)
        let line = Annotation(kind: .line(start: CGPoint(x: 2, y: 50), end: CGPoint(x: 60, y: 50)),
                              style: AnnotationStyle(color: .red, width: .thick, fontSize: 18))
        let atStart = MoveClamp.visibleLength([CGPoint(x: 2, y: 50), CGPoint(x: 60, y: 50)], in: strip)
        #expect(abs(atStart - 4) < 1e-9)
        let delta = CGVector(dx: 2, dy: 30)
        #expect(MoveClamp.clamp(delta, bounds: line.bounds(scale: 1), within: strip, minVisible: 16) == delta)
        let d = MoveClamp.clamp(delta, annotation: line, within: strip, minVisible: 16, scale: 1)
        #expect(d.dy == 30)
        let (s, e) = endpoints(line.moved(by: d))
        #expect(MoveClamp.visibleLength([s, e], in: strip) >= atStart)
    }

    @Test func slidePathExercised() {
        // A vertical line dragged far down and to the right. Only the vertical part is limited (≥ 16 px must
        // stay above the bottom edge); the horizontal part is free. Shortening the whole move along the drag
        // direction stops short on x too; the axis slide recovers the full horizontal move.
        let line = Annotation(kind: .line(start: CGPoint(x: 30, y: 10), end: CGPoint(x: 30, y: 90)), style: .default)
        let d = MoveClamp.clamp(CGVector(dx: 60, dy: 500), annotation: line, within: area, minVisible: 16, scale: 1)
        // Box clamp gives (60, 76), which shows 14 px. The radial candidate is ≈ (58.4, 74); the slide is (60, 74).
        #expect(d.dx == 60)
        #expect(abs(d.dy - 74) < 0.01)
        let (s, e) = endpoints(line.moved(by: d))
        #expect(MoveClamp.visibleLength([s, e], in: area) >= 16 - 1e-3)
    }
}
