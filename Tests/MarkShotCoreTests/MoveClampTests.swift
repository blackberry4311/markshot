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
}
