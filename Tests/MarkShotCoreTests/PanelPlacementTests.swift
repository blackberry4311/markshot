import CoreGraphics
import Testing

@testable import MarkShotCore

@Suite struct PanelPlacementTests {
    private let screen = CGRect(x: 0, y: 0, width: 1000, height: 800)
    private let panel = CGSize(width: 200, height: 300)

    @Test func centredBelowTheAnchor() {
        let anchor = CGRect(x: 490, y: 700, width: 20, height: 20)
        let o = PanelPlacement.origin(panelSize: panel, anchor: anchor, visibleFrame: screen)
        #expect(o == CGPoint(x: 400, y: 700 - PanelPlacement.gap - 300))
    }

    @Test func aboveWhenNoRoomBelow() {
        let anchor = CGRect(x: 490, y: 100, width: 20, height: 20)
        let o = PanelPlacement.origin(panelSize: panel, anchor: anchor, visibleFrame: screen)
        #expect(o == CGPoint(x: 400, y: 120 + PanelPlacement.gap))
    }

    @Test func keptOnScreenAtTheEdges() {
        let left = PanelPlacement.origin(panelSize: panel, anchor: CGRect(x: 5, y: 700, width: 20, height: 20),
                                         visibleFrame: screen)
        #expect(left.x == 0)
        let right = PanelPlacement.origin(panelSize: panel, anchor: CGRect(x: 990, y: 700, width: 20, height: 20),
                                          visibleFrame: screen)
        #expect(right.x == 800)
    }

    @Test func noRoomEitherWayStaysOnScreenTopWinning() {
        let tall = CGSize(width: 200, height: 900)
        let o = PanelPlacement.origin(panelSize: tall, anchor: CGRect(x: 490, y: 400, width: 20, height: 20),
                                      visibleFrame: screen)
        #expect(o.y == -100)  // top edge on screen, the bottom runs off
        #expect(o.x == 400)
    }

    @Test func offsetScreen() {
        let second = CGRect(x: 1000, y: -200, width: 800, height: 600)
        let anchor = CGRect(x: 1390, y: 300, width: 20, height: 20)
        let o = PanelPlacement.origin(panelSize: panel, anchor: anchor, visibleFrame: second)
        #expect(o == CGPoint(x: 1300, y: 300 - PanelPlacement.gap - 300))
    }
}
