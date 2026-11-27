import CoreGraphics
import Testing
@testable import MarkShotCore

struct DrawingSessionTests {
    let size = CGSize(width: 400, height: 300)

    func session(_ tool: Tool, start: CGPoint, scale: CGFloat = 1, step: Int = 1, image: CGSize? = nil) -> DrawingSession {
        DrawingSession(tool: tool, style: .default, start: start, imageSize: image ?? size, scale: scale, nextStepNumber: step)
    }

    @Test func shortcutsMatchSpec() {
        #expect(String(Tool.allCases.map(\.shortcut)) == "valrotcnhbk")
        #expect(Set(Tool.allCases.map(\.shortcut)).count == 11)
        #expect(Set(Tool.allCases.map(\.symbolName)).count == 11)
        for tool in Tool.allCases {
            #expect(Tool(shortcut: tool.shortcut) == tool)
            #expect(Tool(shortcut: Character(tool.shortcut.uppercased())) == tool)
        }
        #expect(Tool(shortcut: "x") == nil)
        #expect(Tool(shortcut: "1") == nil)
    }

    @Test func rectDragNormalizes() {
        var s = session(.rect, start: CGPoint(x: 50, y: 30))
        s.drag(to: CGPoint(x: 10, y: 10), constrained: false)
        #expect(s.finish()?.kind == .rect(CGRect(x: 10, y: 10, width: 40, height: 20)))
    }

    @Test func shiftMakesSquare() {
        var s = session(.rect, start: CGPoint(x: 10, y: 10))
        s.drag(to: CGPoint(x: 50, y: 30), constrained: true)
        #expect(s.finish()?.kind == .rect(CGRect(x: 10, y: 10, width: 40, height: 40)))
    }

    @Test func shiftSquareAtEdgeStaysSquare() {
        let image = CGSize(width: 100, height: 100)
        var r = session(.rect, start: CGPoint(x: 80, y: 80), image: image)
        r.drag(to: CGPoint(x: 130, y: 120), constrained: true)
        #expect(r.finish()?.kind == .rect(CGRect(x: 80, y: 80, width: 20, height: 20)))
        var e = session(.ellipse, start: CGPoint(x: 80, y: 80), image: image)
        e.drag(to: CGPoint(x: 130, y: 120), constrained: true)
        #expect(e.finish()?.kind == .ellipse(CGRect(x: 80, y: 80, width: 20, height: 20)))
    }

    @Test func shiftSquareNegativeDirectionAtEdge() {
        var s = session(.rect, start: CGPoint(x: 20, y: 20), image: CGSize(width: 100, height: 100))
        s.drag(to: CGPoint(x: -30, y: -10), constrained: true)
        #expect(s.finish()?.kind == .rect(CGRect(x: 0, y: 0, width: 20, height: 20)))
    }

    // Unequal room on the two axes: plain clamping to the image would give a non-square rect.
    @Test func shiftSquareUnequalRoomStaysSquare() {
        let image = CGSize(width: 100, height: 100)
        var r = session(.rect, start: CGPoint(x: 80, y: 50), image: image)
        r.drag(to: CGPoint(x: 130, y: 120), constrained: true)
        #expect(r.finish()?.kind == .rect(CGRect(x: 80, y: 50, width: 20, height: 20)))
        var e = session(.ellipse, start: CGPoint(x: 20, y: 50), image: image)
        e.drag(to: CGPoint(x: -30, y: 0), constrained: true)
        #expect(e.finish()?.kind == .ellipse(CGRect(x: 0, y: 30, width: 20, height: 20)))
        var m = session(.rect, start: CGPoint(x: 50, y: 90), image: image)
        m.drag(to: CGPoint(x: 0, y: 140), constrained: true)
        #expect(m.finish()?.kind == .rect(CGRect(x: 40, y: 90, width: 10, height: 10)))
    }

    @Test func shiftSnapsArrow() {
        var s = session(.arrow, start: .zero)
        s.drag(to: CGPoint(x: 100, y: 90), constrained: true)
        guard case let .arrow(start, end)? = s.finish()?.kind else { Issue.record("no arrow"); return }
        #expect(start == .zero)
        #expect(abs(end.x - end.y) < 1e-9)
        #expect(abs(hypot(end.x, end.y) - hypot(100, 90)) < 1e-9)
    }

    @Test func tinyDragCreatesNothing() {
        var s = session(.rect, start: CGPoint(x: 10, y: 10))
        s.drag(to: CGPoint(x: 12, y: 11), constrained: false)
        #expect(s.finish() == nil)
    }

    @Test func stepClickUsesNextNumber() {
        let s = session(.step, start: CGPoint(x: 20, y: 30), step: 3)
        #expect(s.finish()?.kind == .step(center: CGPoint(x: 20, y: 30), number: 3))
    }

    @Test func textClickCreatesEmptyText() {
        let s = session(.text, start: CGPoint(x: 5, y: 6))
        #expect(s.finish()?.kind == .text(origin: CGPoint(x: 5, y: 6), string: ""))
    }

    @Test func calloutDefaultBox() {
        // The 320×120 box fits this image, so it is left where it was clicked.
        var s = session(.callout, start: CGPoint(x: 100, y: 100), scale: 2, image: CGSize(width: 800, height: 600))
        s.drag(to: CGPoint(x: 101, y: 101), constrained: false)
        #expect(s.finish()?.kind == .callout(box: CGRect(x: 100, y: 100, width: 320, height: 120), tail: CGPoint(x: 180, y: 300), string: ""))
    }

    @Test func calloutDefaultBoxMovedInside() {
        var s = session(.callout, start: CGPoint(x: 390, y: 290))
        s.drag(to: CGPoint(x: 391, y: 291), constrained: false)
        #expect(s.finish()?.kind == .callout(box: CGRect(x: 240, y: 240, width: 160, height: 60), tail: CGPoint(x: 280, y: 200), string: ""))
    }

    @Test func calloutDefaultBoxUnchangedWhenFits() {
        var s = session(.callout, start: CGPoint(x: 10, y: 10))
        s.drag(to: CGPoint(x: 11, y: 11), constrained: false)
        #expect(s.finish()?.kind == .callout(box: CGRect(x: 10, y: 10, width: 160, height: 60), tail: CGPoint(x: 50, y: 110), string: ""))
    }

    @Test func calloutDefaultBoxFitsTinyImage() {
        var s = session(.callout, start: CGPoint(x: 50, y: 20), image: CGSize(width: 100, height: 40))
        s.drag(to: CGPoint(x: 51, y: 21), constrained: false)
        #expect(s.finish()?.kind == .callout(box: CGRect(x: 0, y: 0, width: 100, height: 40), tail: CGPoint(x: 25, y: 0), string: ""))
    }

    @Test func calloutDraggedBox() {
        var s = session(.callout, start: CGPoint(x: 10, y: 10))
        s.drag(to: CGPoint(x: 110, y: 50), constrained: false)
        #expect(s.finish()?.kind == .callout(box: CGRect(x: 10, y: 10, width: 100, height: 40), tail: CGPoint(x: 35, y: 90), string: ""))
    }

    @Test func cropRectClampedToImage() {
        var s = session(.crop, start: CGPoint(x: 50, y: 50), image: CGSize(width: 100, height: 100))
        s.drag(to: CGPoint(x: 150, y: 150), constrained: false)
        #expect(s.currentRect == CGRect(x: 50, y: 50, width: 50, height: 50))
        #expect(s.preview == nil)
        #expect(s.finish() == nil)
    }

    @Test func rectShapeClampedToImage() {
        var s = session(.rect, start: CGPoint(x: 350, y: 250))
        s.drag(to: CGPoint(x: 500, y: 400), constrained: false)
        #expect(s.finish()?.kind == .rect(CGRect(x: 350, y: 250, width: 50, height: 50)))
    }

    @Test func previewMatchesFinish() {
        var s = session(.ellipse, start: CGPoint(x: 0, y: 0))
        s.drag(to: CGPoint(x: 30, y: 20), constrained: false)
        #expect(s.preview == s.finish())
        #expect(session(.select, start: .zero).preview == nil)
    }
}
