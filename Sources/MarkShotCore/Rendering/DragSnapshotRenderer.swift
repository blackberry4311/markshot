import CoreGraphics
import Foundation

/// Renders the snapshot a drag is drawn over (`GestureLayers`): the document minus `excluding`, exactly as the
/// canvas draws it into `rect` (view points) at `deviceScale` device pixels per point, on `background` (the
/// canvas's background, so highlighters multiply over the same colour as on screen).
public enum DragSnapshotRenderer {
    public static func render(_ doc: MarkupDocument, excluding: Set<UUID>, transform t: CanvasTransform,
                              visibleImageRect: CGRect, rect: CGRect, deviceScale: CGFloat,
                              colorSpace: CGColorSpace, background: CGColor) -> CGImage? {
        let width = Int((rect.width * deviceScale).rounded(.up)), height = Int((rect.height * deviceScale).rounded(.up))
        guard width > 0, height > 0, deviceScale > 0,
              let ctx = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                                  space: colorSpace,
                                  bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue
                                      | CGBitmapInfo.byteOrder32Little.rawValue) else { return nil }
        ctx.setFillColor(background)
        ctx.fill(CGRect(x: 0, y: 0, width: width, height: height))
        // y-down device pixels, then view points with `rect`'s top-left at the origin, then image pixels.
        ctx.translateBy(x: 0, y: CGFloat(height))
        ctx.scaleBy(x: 1, y: -1)
        ctx.scaleBy(x: deviceScale, y: deviceScale)
        ctx.translateBy(x: -rect.minX, y: -rect.minY)
        ctx.translateBy(x: t.offset.x, y: t.offset.y)
        ctx.scaleBy(x: t.zoom, y: t.zoom)
        ctx.clip(to: visibleImageRect)
        ctx.interpolationQuality = CanvasInterpolation.quality(zoom: t.zoom, backingScale: deviceScale)
        // A bitmap's base space is device pixels (a window's is points), so the shadow needs no backing-scale
        // correction here: backingScale 1.
        AnnotationRenderer.draw(doc, in: ctx, excluding: excluding, backingScale: 1)
        return ctx.makeImage()
    }
}
