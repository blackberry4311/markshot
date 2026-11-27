import CoreGraphics
import Testing
@testable import MarkShotCore

@Suite struct CanvasInterpolationTests {
    @Test func interpolation() {
        #expect(CanvasInterpolation.quality(zoom: 1, backingScale: 1) == .none)
        #expect(CanvasInterpolation.quality(zoom: 1, backingScale: 2) == .none)
        #expect(CanvasInterpolation.quality(zoom: 1.25, backingScale: 2) == .high)
        #expect(CanvasInterpolation.quality(zoom: 0.5, backingScale: 2) == .none)
        #expect(CanvasInterpolation.quality(zoom: 0.4, backingScale: 2) == .high)
        #expect(CanvasInterpolation.quality(zoom: 0.5, backingScale: 1) == .high)
    }

    @Test func nearlyWholeCountsAsWhole() {
        #expect(CanvasInterpolation.quality(zoom: 1.0004, backingScale: 2) == .none)
        #expect(CanvasInterpolation.quality(zoom: 1.002, backingScale: 2) == .high)
    }
}
