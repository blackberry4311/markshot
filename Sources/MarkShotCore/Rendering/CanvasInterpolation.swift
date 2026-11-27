import CoreGraphics

/// How the canvas resamples the image: nearest-neighbour when each image pixel covers a whole number of
/// device pixels (1×, 2×, …), so it stays crisp; high quality otherwise, so non-integer zooms look smooth.
public enum CanvasInterpolation {
    public static func quality(zoom: CGFloat, backingScale: CGFloat) -> CGInterpolationQuality {
        let devicePerPixel = zoom * backingScale
        let whole = devicePerPixel.rounded()
        return whole >= 1 && abs(devicePerPixel - whole) <= 0.001 ? .none : .high
    }
}
