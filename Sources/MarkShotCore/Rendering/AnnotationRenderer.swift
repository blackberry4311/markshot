import CoreGraphics
import Foundation

public enum AnnotationRenderer {
    /// sRGB RGBA8 bitmap context, flipped so callers draw in image pixels, y-down.
    public static func makeContext(size: CGSize) -> CGContext {
        let w = max(1, Int(size.width)), h = max(1, Int(size.height))
        let ctx = CGContext(
            data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpace(name: CGColorSpace.sRGB)!,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        ctx.translateBy(x: 0, y: CGFloat(h))
        ctx.scaleBy(x: 1, y: -1)
        return ctx
    }

    /// Draws the base image, then each pixelate region as a pixelated tile over it, then the other
    /// annotations in array order. Only the pixelated rects are processed, so redraws stay cheap.
    /// `ctx` user space must already be image pixels, y-down (caller flips). Ignores cropRect.
    public static func draw(_ doc: MarkupDocument, in ctx: CGContext, excluding: Set<UUID> = []) {
        let visible = doc.annotations.filter { !excluding.contains($0.id) }
        let block = Pixelator.blockSize(scale: doc.scale)
        let height = CGFloat(doc.image.height)
        // CGContext.draw puts the image upright in y-up space; counter-flip for our y-down space.
        ctx.saveGState()
        ctx.translateBy(x: 0, y: height)
        ctx.scaleBy(x: 1, y: -1)
        ctx.draw(doc.image, in: CGRect(x: 0, y: 0, width: CGFloat(doc.image.width), height: height))
        for a in visible {
            guard case .pixelate(let r) = a.kind,
                  let tile = Pixelator.pixelatedTile(doc.image, rect: r, blockSize: block) else { continue }
            ctx.draw(tile.image, in: Pixelator.tileRectInYUp(tile.rect, imageHeight: doc.image.height))
        }
        ctx.restoreGState()

        for a in visible { draw(a, scale: doc.scale, in: ctx) }
    }

    // MARK: - Per-annotation drawing

    private static func draw(_ a: Annotation, scale: CGFloat, in ctx: CGContext) {
        let color = a.style.color.cgColor
        let lineWidth = a.style.width.points * scale
        switch a.kind {
        case .pixelate:
            return  // applied to the base image; no stroke
        case .highlight(let r):
            ctx.saveGState()
            ctx.setBlendMode(.multiply)
            ctx.setFillColor(color.copy(alpha: 0.35)!)
            ctx.fill(r.standardized)
            ctx.restoreGState()
        default:
            ctx.saveGState()
            let shadow = shadowGeometry(scale: scale, in: ctx)
            ctx.setShadow(offset: shadow.offset, blur: shadow.blur, color: CGColor(gray: 0, alpha: 0.35))
            ctx.beginTransparencyLayer(auxiliaryInfo: nil)
            drawShape(a.kind, style: a.style, color: color, lineWidth: lineWidth, scale: scale, in: ctx)
            ctx.endTransparencyLayer()
            ctx.restoreGState()
        }
    }

    /// Shadow offset and blur ignore the CTM, so map the image-space shadow (1 pt down, 3 pt blur)
    /// through it. Correct for the y-up bitmap from `makeContext` and for a flipped, zoomed NSView.
    private static func shadowGeometry(scale: CGFloat, in ctx: CGContext) -> (offset: CGSize, blur: CGFloat) {
        let t = ctx.userSpaceToDeviceSpaceTransform
        let offset = CGSize(width: 0, height: scale).applying(t)  // linear part only
        let linearScale = sqrt(abs(t.a * t.d - t.b * t.c))
        return (offset, 3 * scale * linearScale)
    }

    private static func drawShape(_ kind: AnnotationKind, style: AnnotationStyle, color: CGColor,
                                  lineWidth: CGFloat, scale: CGFloat, in ctx: CGContext) {
        ctx.setStrokeColor(color)
        ctx.setFillColor(color)
        ctx.setLineWidth(lineWidth)
        ctx.setLineCap(.round)
        ctx.setLineJoin(.round)
        switch kind {
        case .line(let s, let e):
            ctx.move(to: s)
            ctx.addLine(to: e)
            ctx.strokePath()
        case .arrow(let s, let e):
            drawArrow(from: s, to: e, lineWidth: lineWidth, scale: scale, in: ctx)
        case .rect(let r):
            ctx.setLineJoin(.miter)
            ctx.stroke(r.standardized)
        case .ellipse(let r):
            ctx.strokeEllipse(in: r.standardized)
        case .text(let origin, let string):
            drawText(string, at: origin, fontSize: style.fontSize * scale, color: color, outline: 2 * scale, in: ctx)
        case .callout(let box, let tail, let string):
            drawCallout(box: box.standardized, tail: tail, string: string, fontSize: style.fontSize * scale,
                        scale: scale, in: ctx)
        case .step(let c, let n):
            let d = Annotation.stepDiameterPoints * scale
            ctx.fillEllipse(in: CGRect(x: c.x - d / 2, y: c.y - d / 2, width: d, height: d))
            let layout = TextLayout(String(n), fontSize: d * 0.55)
            ctx.setFillColor(CGColor(gray: 1, alpha: 1))
            layout.draw(at: CGPoint(x: c.x - layout.size.width / 2, y: c.y - layout.size.height / 2), in: ctx)
        case .highlight, .pixelate:
            break
        }
    }

    private static func drawArrow(from s: CGPoint, to e: CGPoint, lineWidth: CGFloat, scale: CGFloat,
                                  in ctx: CGContext) {
        let dx = e.x - s.x, dy = e.y - s.y
        let len = hypot(dx, dy)
        guard len > 0 else { return }
        let ux = dx / len, uy = dy / len
        let headLength = min(max(12 * scale, 4 * lineWidth), len)
        let base = CGPoint(x: e.x - ux * headLength, y: e.y - uy * headLength)
        // Shaft stops at the head's base.
        ctx.move(to: s)
        ctx.addLine(to: base)
        ctx.strokePath()
        let half = headLength * tan(.pi / 6)  // 30 degree half-angle
        let nx = -uy, ny = ux
        ctx.move(to: e)
        ctx.addLine(to: CGPoint(x: base.x + nx * half, y: base.y + ny * half))
        ctx.addLine(to: CGPoint(x: base.x - nx * half, y: base.y - ny * half))
        ctx.closePath()
        ctx.fillPath()
    }

    private static func drawText(_ string: String, at origin: CGPoint, fontSize: CGFloat, color: CGColor,
                                 outline: CGFloat, in ctx: CGContext) {
        let layout = TextLayout(string, fontSize: fontSize)
        ctx.saveGState()
        // White halo extending `outline` beyond the glyphs (stroke is centred on the edge).
        ctx.setTextDrawingMode(.stroke)
        ctx.setStrokeColor(CGColor(gray: 1, alpha: 1))
        ctx.setLineWidth(outline * 2)
        ctx.setLineJoin(.round)
        layout.draw(at: origin, in: ctx)
        ctx.setTextDrawingMode(.fill)
        ctx.setFillColor(color)
        layout.draw(at: origin, in: ctx)
        ctx.restoreGState()
    }

    private static func drawCallout(box: CGRect, tail: CGPoint, string: String, fontSize: CGFloat,
                                    scale: CGFloat, in ctx: CGContext) {
        let radius = min(8 * scale, box.width / 2, box.height / 2)
        ctx.addPath(CGPath(roundedRect: box, cornerWidth: radius, cornerHeight: radius, transform: nil))
        ctx.fillPath()
        if !box.insetBy(dx: -0.5, dy: -0.5).contains(tail) {
            let half = 8 * scale
            let cx = box.midX, cy = box.midY
            let rx = (tail.x - cx) / max(box.width, 1), ry = (tail.y - cy) / max(box.height, 1)
            let a: CGPoint, b: CGPoint
            if abs(rx) >= abs(ry) {
                let x = rx > 0 ? box.maxX : box.minX
                let y = min(max(tail.y, box.minY + radius + half), box.maxY - radius - half)
                a = CGPoint(x: x, y: y - half); b = CGPoint(x: x, y: y + half)
            } else {
                let y = ry > 0 ? box.maxY : box.minY
                let x = min(max(tail.x, box.minX + radius + half), box.maxX - radius - half)
                a = CGPoint(x: x - half, y: y); b = CGPoint(x: x + half, y: y)
            }
            ctx.move(to: a)
            ctx.addLine(to: tail)
            ctx.addLine(to: b)
            ctx.closePath()
            ctx.fillPath()
        }
        let pad = Annotation.calloutPaddingPoints * scale
        ctx.setFillColor(CGColor(gray: 1, alpha: 1))
        TextLayout(string, fontSize: fontSize).draw(at: CGPoint(x: box.minX + pad, y: box.minY + pad), in: ctx)
    }
}
