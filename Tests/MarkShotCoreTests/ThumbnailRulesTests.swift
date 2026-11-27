import Testing
import Foundation
import CoreGraphics
@testable import MarkShotCore

@Suite struct ThumbnailRulesTests {
    // MARK: size
    @Test func sizeFitsWide() {
        #expect(ThumbnailLayout.size(forImage: CGSize(width: 2880, height: 900)) == CGSize(width: 200, height: 63))
    }

    @Test func sizeFitsTall() {
        #expect(ThumbnailLayout.size(forImage: CGSize(width: 600, height: 1800)) == CGSize(width: 47, height: 140))
    }

    @Test func sizeNeverUpscales() {
        #expect(ThumbnailLayout.size(forImage: CGSize(width: 100, height: 50)) == CGSize(width: 100, height: 50))
    }

    @Test func sizeSidesAtLeastOne() {
        let s = ThumbnailLayout.size(forImage: CGSize(width: 100000, height: 10))
        #expect(s.width == 200 && s.height == 1)
    }

    // MARK: frames
    @Test func newestAtBottomRight() {
        let visible = CGRect(x: 0, y: 0, width: 1440, height: 900)
        let sizes = [CGSize(width: 200, height: 100), CGSize(width: 150, height: 90)]
        let result = ThumbnailLayout.frames(sizes: sizes, in: visible)
        #expect(result.overflow == 0)
        #expect(result.frames.count == 2)
        let newest = result.frames[1]
        #expect(newest.origin == CGPoint(x: 1440 - 16 - 150, y: 16))
        let older = result.frames[0]
        let expectedX: CGFloat = 1440 - 16 - 200
        #expect(older.origin.x == expectedX)
        #expect(older.minY == newest.maxY + 8)
    }

    @Test func framesRespectOffsetVisibleFrame() {
        let visible = CGRect(x: 1440, y: 100, width: 1920, height: 1000)
        let result = ThumbnailLayout.frames(sizes: [CGSize(width: 200, height: 100)], in: visible)
        #expect(result.frames[0].origin == CGPoint(x: 1440 + 1920 - 16 - 200, y: 100 + 16))
    }

    @Test func overflowDropsOldest() {
        let visible = CGRect(x: 0, y: 0, width: 1440, height: 400)
        let sizes = Array(repeating: CGSize(width: 200, height: 140), count: 4)
        let result = ThumbnailLayout.frames(sizes: sizes, in: visible)
        // available height 368: 2 frames = 288, 3 = 436 -> 2 fit
        #expect(result.overflow == 2)
        #expect(result.frames.count == sizes.count - result.overflow)
        #expect(result.frames.allSatisfy { $0.maxY <= visible.maxY - 16 })
    }

    @Test func emptySizesYieldNothing() {
        let result = ThumbnailLayout.frames(sizes: [], in: CGRect(x: 0, y: 0, width: 100, height: 100))
        #expect(result.frames.isEmpty && result.overflow == 0)
    }

    // MARK: gesture
    @Test func classifyUndecidedUnderSlop() {
        #expect(ThumbnailGesture.classify(dx: 2, dy: 2) == .undecided)
    }

    @Test func classifyRightIsSwipe() {
        #expect(ThumbnailGesture.classify(dx: 20, dy: 3) == .swipe)
    }

    @Test func classifyUpOrLeftIsDragOut() {
        #expect(ThumbnailGesture.classify(dx: 0, dy: 20) == .dragOut)
        #expect(ThumbnailGesture.classify(dx: -20, dy: 0) == .dragOut)
    }

    @Test func classifySteepRightIsDragOut() {
        #expect(ThumbnailGesture.classify(dx: 10, dy: 8) == .dragOut)
    }

    @Test func swipeThreshold() {
        #expect(!ThumbnailGesture.swipeDismisses(dx: 59))
        #expect(ThumbnailGesture.swipeDismisses(dx: 60))
    }

    // MARK: dismissal
    @Test func dismissalFollowsAutoSave() {
        #expect(ThumbnailDismissal.outcome(autoSaveOnClose: true) == .save)
        #expect(ThumbnailDismissal.outcome(autoSaveOnClose: false) == .discard)
    }
}
