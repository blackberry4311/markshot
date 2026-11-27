import CoreGraphics

/// Maps image pixels to view points (flipped, y-down view): scale + offset only.
public struct CanvasTransform: Equatable {
    /// View points per image pixel.
    public var zoom: CGFloat
    /// View position of the image origin.
    public var offset: CGPoint

    public init(zoom: CGFloat, offset: CGPoint) {
        self.zoom = zoom
        self.offset = offset
    }

    /// Largest zoom that fits the image in the view, never above actual size (1/scale); image centered.
    public static func fit(imageSize: CGSize, scale: CGFloat, in viewSize: CGSize) -> CanvasTransform {
        guard imageSize.width > 0, imageSize.height > 0 else {
            return CanvasTransform(zoom: 1 / scale, offset: .zero)
        }
        let zoom = min(viewSize.width / imageSize.width, viewSize.height / imageSize.height, 1 / scale)
        let offset = CGPoint(
            x: (viewSize.width - imageSize.width * zoom) / 2,
            y: (viewSize.height - imageSize.height * zoom) / 2)
        return CanvasTransform(zoom: zoom, offset: offset)
    }

    public func toView(_ p: CGPoint) -> CGPoint {
        CGPoint(x: p.x * zoom + offset.x, y: p.y * zoom + offset.y)
    }

    public func toView(_ r: CGRect) -> CGRect {
        CGRect(
            x: r.origin.x * zoom + offset.x, y: r.origin.y * zoom + offset.y,
            width: r.width * zoom, height: r.height * zoom)
    }

    public func toImage(_ p: CGPoint) -> CGPoint {
        CGPoint(x: (p.x - offset.x) / zoom, y: (p.y - offset.y) / zoom)
    }
}
