import CoreGraphics

/// Keeps a moved annotation on the image (or crop).
public enum MoveClamp {
    /// Clamp `delta` so `bounds.offsetBy(delta)` keeps at least `min(minVisible, bounds.width/height)` overlap with `area` on each axis.
    /// The required overlap is also capped at the area's size on that axis, so a range always exists. A move never
    /// pushes the bounds further out than they already are, so bounds that start outside the range do not jump.
    public static func clamp(_ delta: CGVector, bounds: CGRect, within area: CGRect, minVisible: CGFloat) -> CGVector {
        CGVector(
            dx: clamp(delta.dx, min: bounds.minX, size: bounds.width, areaMin: area.minX, areaSize: area.width,
                      minVisible: minVisible),
            dy: clamp(delta.dy, min: bounds.minY, size: bounds.height, areaMin: area.minY, areaSize: area.height,
                      minVisible: minVisible))
    }

    private static func clamp(_ d: CGFloat, min start: CGFloat, size: CGFloat, areaMin: CGFloat, areaSize: CGFloat,
                              minVisible: CGFloat) -> CGFloat {
        let overlap = Swift.max(0, Swift.min(minVisible, size, areaSize))
        let lower = Swift.min(areaMin + overlap - size, start)
        let upper = Swift.max(areaMin + areaSize - overlap, start)
        return Swift.min(Swift.max(start + d, lower), upper) - start
    }
}
