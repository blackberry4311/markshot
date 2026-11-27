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
}
