import CoreGraphics
import Testing

@testable import MarkShotCore

@Suite struct WindowFitTests {
    private let screen = CGSize(width: 1000, height: 800)
    private let chrome = CGSize(width: 0, height: 28)
    private let minContent = CGSize(width: 320, height: 240)

    private func content(_ visible: CGSize, scale: CGFloat = 1) -> CGSize {
        WindowFit.contentSize(visible: visible, scale: scale, visibleFrame: screen, chrome: chrome,
                              toolbarHeight: 40, minContent: minContent)
    }

    @Test func smallImageAtActualSizePlusToolbar() {
        #expect(content(CGSize(width: 400, height: 300)) == CGSize(width: 400, height: 340))
    }

    @Test func retinaPixelsBecomePoints() {
        #expect(content(CGSize(width: 800, height: 600), scale: 2) == CGSize(width: 400, height: 340))
    }

    @Test func largeImageIsCappedAt85PercentKeepingAspect() {
        // Max canvas: 850 × (680 − 28 − 40 = 612). 2000 × 1000 is width-limited: factor 0.425 → 850 × 425.
        #expect(content(CGSize(width: 2000, height: 1000)) == CGSize(width: 850, height: 465))
        // 1000 × 2000 is height-limited: factor 0.306 → 306 × 612.
        #expect(content(CGSize(width: 1000, height: 2000)) == CGSize(width: 320, height: 652))
    }

    @Test func tinyCropIsHeldAtMinimumSize() {
        #expect(content(CGSize(width: 20, height: 10)) == CGSize(width: 320, height: 240))
    }

    @Test func customFractionIsUsed() {
        let c = WindowFit.contentSize(visible: CGSize(width: 2000, height: 100), scale: 1, visibleFrame: screen,
                                      chrome: .zero, toolbarHeight: 0, minContent: .zero, maxFraction: 0.5)
        #expect(c == CGSize(width: 500, height: 25))
    }

    // MARK: - Frame keeping the top-left corner

    private let visibleFrame = CGRect(x: 0, y: 100, width: 1000, height: 800)  // AppKit, y up

    @Test func keepsTopLeftCorner() {
        let old = CGRect(x: 100, y: 300, width: 600, height: 500)  // top at 800
        let new = WindowFit.frame(keepingTopLeftOf: old, size: CGSize(width: 300, height: 200), within: visibleFrame)
        #expect(new == CGRect(x: 100, y: 600, width: 300, height: 200))
    }

    @Test func growingPastTheRightOrBottomMovesBackOnScreen() {
        let old = CGRect(x: 700, y: 500, width: 200, height: 200)  // top at 700
        let new = WindowFit.frame(keepingTopLeftOf: old, size: CGSize(width: 500, height: 700), within: visibleFrame)
        #expect(new == CGRect(x: 500, y: 100, width: 500, height: 700))
    }

    @Test func windowAboveOrLeftOfScreenIsMovedOn() {
        let old = CGRect(x: -50, y: 800, width: 200, height: 200)  // top at 1000, above the visible frame
        let new = WindowFit.frame(keepingTopLeftOf: old, size: CGSize(width: 200, height: 200), within: visibleFrame)
        #expect(new == CGRect(x: 0, y: 700, width: 200, height: 200))
    }
}
