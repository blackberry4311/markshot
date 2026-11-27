import Foundation
import CoreGraphics

/// Geometry for the floating screenshot thumbnails (AppKit coordinates, y up).
public enum ThumbnailLayout {
    /// Aspect-fit `imageSize` into `maxSize` without upscaling; whole points, each side >= 1.
    public static func size(forImage imageSize: CGSize,
                            maxSize: CGSize = CGSize(width: 200, height: 140)) -> CGSize {
        guard imageSize.width > 0, imageSize.height > 0 else { return CGSize(width: 1, height: 1) }
        let scale = min(1, maxSize.width / imageSize.width, maxSize.height / imageSize.height)
        return CGSize(width: max(1, (imageSize.width * scale).rounded()),
                      height: max(1, (imageSize.height * scale).rounded()))
    }

    /// Stacks thumbnails up from the bottom-right corner. `sizes` is oldest first; the newest
    /// (last) sits in the corner. Older ones that don't fit vertically are dropped and counted
    /// in `overflow`; returned frames correspond to `sizes.suffix(sizes.count - overflow)`.
    public static func frames(sizes: [CGSize], in visibleFrame: CGRect,
                              margin: CGFloat = 16, spacing: CGFloat = 8) -> (frames: [CGRect], overflow: Int) {
        let right = visibleFrame.maxX - margin
        let top = visibleFrame.maxY - margin
        var y = visibleFrame.minY + margin
        var placed: [CGRect] = []   // newest first
        for size in sizes.reversed() {
            let frame = CGRect(x: right - size.width, y: y, width: size.width, height: size.height)
            if frame.maxY > top { break }
            placed.append(frame)
            y = frame.maxY + spacing
        }
        return (placed.reversed(), sizes.count - placed.count)
    }
}

public enum ThumbnailGesture: Equatable {
    case undecided, swipe, dragOut

    public static func classify(dx: CGFloat, dy: CGFloat, slop: CGFloat = 4) -> ThumbnailGesture {
        if (dx * dx + dy * dy).squareRoot() < slop { return .undecided }
        if dx > 0 && abs(dy) <= dx / 2 { return .swipe }
        return .dragOut
    }

    public static func swipeDismisses(dx: CGFloat, threshold: CGFloat = 60) -> Bool {
        dx >= threshold
    }
}

public enum ThumbnailDismissal: Equatable {
    case save, discard

    public static func outcome(autoSaveOnClose: Bool) -> ThumbnailDismissal {
        autoSaveOnClose ? .save : .discard
    }
}
