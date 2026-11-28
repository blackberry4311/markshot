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
    /// `backingScale` is the device pixels per base-space unit already in the CTM: the window's backing
    /// scale on screen, 1 (the default) for export bitmaps. It is factored out of the shadow, which
    /// Core Graphics applies in base space.
    public static func draw(_ doc: MarkupDocument, in ctx: CGContext, excluding: Set<UUID> = [],
                            backingScale: CGFloat = 1) {
        draw(doc, in: ctx, excluding: excluding, backingScale: backingScale, clipLayers: true)
    }

    /// `clipLayers: false` draws each shadowed shape's transparency layer over the whole clip, as before
    /// v0.3; tests use it as the reference the clipped (faster) output must match pixel for pixel.
    static func draw(_ doc: MarkupDocument, in ctx: CGContext, excluding: Set<UUID> = [],
                     backingScale: CGFloat, clipLayers: Bool) {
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

        for a in visible { draw(a, scale: doc.scale, backingScale: backingScale, clipLayer: clipLayers, in: ctx) }
    }

    /// Draws `annotations` in order over whatever `ctx` already holds, exactly as `draw(_:in:)` draws them over
    /// the base image (same shadows, layers and blending). Pixelate regions are skipped: they belong to the base
    /// image. Used to draw a drag on top of a snapshot (`GestureLayers`).
    public static func drawAnnotations(_ annotations: [Annotation], scale: CGFloat, in ctx: CGContext,
                                       backingScale: CGFloat = 1) {
        for a in annotations {
            if case .pixelate = a.kind { continue }
            draw(a, scale: scale, backingScale: backingScale, clipLayer: true, in: ctx)
        }
    }

    // MARK: - Per-annotation drawing

    private static func draw(_ a: Annotation, scale: CGFloat, backingScale: CGFloat, clipLayer: Bool,
                             in ctx: CGContext) {
        let color = a.style.color.cgColor
        let lineWidth = a.style.width.points * scale
        if isShadowed(a.kind) {
            ctx.saveGState()
            if clipLayer { ctx.clip(to: layerClip(a, lineWidth: lineWidth, scale: scale, in: ctx)) }
            let shadow = shadowGeometry(scale: scale, backingScale: backingScale, in: ctx)
            ctx.setShadow(offset: shadow.offset, blur: shadow.blur, color: CGColor(gray: 0, alpha: 0.35))
            ctx.beginTransparencyLayer(auxiliaryInfo: nil)
            drawShape(a.kind, style: a.style, color: color, lineWidth: lineWidth, scale: scale, in: ctx)
            ctx.endTransparencyLayer()
            ctx.restoreGState()
        } else if case .highlight(let r) = a.kind {
            ctx.saveGState()
            ctx.setBlendMode(.multiply)
            ctx.setFillColor(color.copy(alpha: 0.35)!)
            ctx.fill(r.standardized)
            ctx.restoreGState()
        }
        // .pixelate is applied to the base image; it has no stroke.
    }

    /// Whether a kind is drawn with a drop shadow. Highlight (a multiply fill) and pixelate (applied to the
    /// base image) are not. `draw` and `layerClip` both use this, so the shapes that are measured are exactly
    /// the shapes that are shadowed.
    static func isShadowed(_ kind: AnnotationKind) -> Bool {
        switch kind {
        case .highlight, .pixelate: return false
        case .arrow, .line, .rect, .ellipse, .text, .callout, .step, .stroke: return true
        }
    }

    /// Shadow offset and blur in image-space points (times the annotation scale), shared by the drawing and
    /// the layer clip.
    static let shadowOffsetPoints: CGFloat = 1
    static let shadowBlurPoints: CGFloat = 3

    /// Shadow offset and blur ignore the CTM: they are applied in base space. Map the image-space shadow
    /// (1 pt down, 3 pt blur) through the CTM to device pixels, then divide by `backingScale`, the device
    /// pixels per base-space unit (a Retina window's base space is points). Correct for the y-up bitmap from
    /// `makeContext` (backing 1) and for a flipped, zoomed NSView on any display.
    static func shadowGeometry(scale: CGFloat, backingScale: CGFloat,
                               in ctx: CGContext) -> (offset: CGSize, blur: CGFloat) {
        let t = ctx.userSpaceToDeviceSpaceTransform
        let b = backingScale > 0 ? backingScale : 1
        let device = CGSize(width: 0, height: shadowOffsetPoints * scale).applying(t)  // linear part only
        let linearScale = sqrt(abs(t.a * t.d - t.b * t.c))
        return (CGSize(width: device.width / b, height: device.height / b), shadowBlurPoints * scale * linearScale / b)
    }

    /// User-space rect holding everything a shadowed shape and its shadow can paint: the shape's ink (stroke,
    /// arrowhead, text halo, callout tail and text) outset by the shadow's offset and blur, plus two device
    /// pixels for antialiasing. Clipping the transparency layer to it keeps the layer small; nothing outside
    /// it is painted, so the output is unchanged.
    private static func layerClip(_ a: Annotation, lineWidth: CGFloat, scale: CGFloat, in ctx: CGContext) -> CGRect {
        let t = ctx.userSpaceToDeviceSpaceTransform
        let linearScale = max(sqrt(abs(t.a * t.d - t.b * t.c)), 1e-6)
        let shadowOffset = shadowOffsetPoints * scale, shadowBlur = shadowBlurPoints * scale  // image space, as in shadowGeometry
        let outset = shadowOffset + 2 * shadowBlur + 2 / linearScale
        // Only shadowed kinds are measured; anything else has no layer to clip.
        guard isShadowed(a.kind), let ink = inkBounds(a, lineWidth: lineWidth, scale: scale) else {
            return .infinite
        }
        return ink.insetBy(dx: -outset, dy: -outset)
    }

    /// Image-space bounds of a shape's ink, generous where glyphs can overhang their typographic box.
    private static func inkBounds(_ a: Annotation, lineWidth: CGFloat, scale: CGFloat) -> CGRect? {
        func box(_ points: [CGPoint]) -> CGRect {
            let xs = points.map(\.x), ys = points.map(\.y)
            return CGRect(x: xs.min()!, y: ys.min()!, width: xs.max()! - xs.min()!, height: ys.max()! - ys.min()!)
        }
        func textBox(_ string: String, at origin: CGPoint, fontSize: CGFloat, halo: CGFloat) -> CGRect {
            let size = TextLayout(string, fontSize: fontSize).size
            let m = halo + fontSize / 2  // halo, plus glyph overhang past the typographic box
            return CGRect(origin: origin, size: size).insetBy(dx: -m, dy: -m)
        }
        switch a.kind {
        case .line(let s, let e):
            return box([s, e]).insetBy(dx: -lineWidth / 2, dy: -lineWidth / 2)
        case .arrow(let s, let e):
            var points = [s, e]
            if let head = arrowHead(from: s, to: e, lineWidth: lineWidth, scale: scale) {
                points += [head.left, head.right]
            }
            return box(points).insetBy(dx: -lineWidth / 2, dy: -lineWidth / 2)
        case .rect(let r):
            return r.standardized.insetBy(dx: -lineWidth, dy: -lineWidth)  // miter corners
        case .ellipse(let r):
            return r.standardized.insetBy(dx: -lineWidth / 2, dy: -lineWidth / 2)
        case .text(let origin, let string):
            return textBox(string, at: origin, fontSize: a.style.fontSize * scale, halo: 2 * scale)
        case .callout(let b, let tail, let string):
            let box = b.standardized
            let pad = Annotation.calloutPaddingPoints * scale
            let text = textBox(string, at: CGPoint(x: box.minX + pad, y: box.minY + pad),
                               fontSize: a.style.fontSize * scale, halo: 0)
            return box.union(CGRect(origin: tail, size: .zero)).union(text)
        case .step(let c, let n):
            let d = Annotation.stepDiameterPoints * scale
            let circle = CGRect(x: c.x - d / 2, y: c.y - d / 2, width: d, height: d)
            let size = TextLayout(String(n), fontSize: d * 0.55).size
            let text = textBox(String(n), at: CGPoint(x: c.x - size.width / 2, y: c.y - size.height / 2),
                               fontSize: d * 0.55, halo: 0)
            return circle.union(text)
        case .stroke(let points):
            return Annotation.box(points).insetBy(dx: -lineWidth / 2, dy: -lineWidth / 2)
        case .highlight, .pixelate:
            return nil  // not shadowed (see `isShadowed`)
        }
    }

    /// The arrowhead: its base on the shaft, and its two back corners. Nil for a zero-length arrow.
    private static func arrowHead(from s: CGPoint, to e: CGPoint, lineWidth: CGFloat,
                                  scale: CGFloat) -> (base: CGPoint, left: CGPoint, right: CGPoint)? {
        let dx = e.x - s.x, dy = e.y - s.y
        let len = hypot(dx, dy)
        guard len > 0 else { return nil }
        let ux = dx / len, uy = dy / len
        let headLength = min(max(12 * scale, 4 * lineWidth), len)
        let base = CGPoint(x: e.x - ux * headLength, y: e.y - uy * headLength)
        let half = headLength * tan(.pi / 6)  // 30 degree half-angle
        let nx = -uy, ny = ux
        return (base, CGPoint(x: base.x + nx * half, y: base.y + ny * half),
                CGPoint(x: base.x - nx * half, y: base.y - ny * half))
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
                        textColor: style.color.textColor.cgColor, scale: scale, in: ctx)
        case .step(let c, let n):
            let d = Annotation.stepDiameterPoints * scale
            ctx.fillEllipse(in: CGRect(x: c.x - d / 2, y: c.y - d / 2, width: d, height: d))
            let layout = TextLayout(String(n), fontSize: d * 0.55)
            ctx.setFillColor(style.color.textColor.cgColor)
            layout.draw(at: CGPoint(x: c.x - layout.size.width / 2, y: c.y - layout.size.height / 2), in: ctx)
        case .stroke(let points):
            if points.count == 1, let c = points.first {
                ctx.fillEllipse(in: CGRect(x: c.x - lineWidth / 2, y: c.y - lineWidth / 2, width: lineWidth, height: lineWidth))
            } else {
                ctx.addPath(StrokePath.path(points))
                ctx.strokePath()
            }
        case .highlight, .pixelate:
            break
        }
    }

    private static func drawArrow(from s: CGPoint, to e: CGPoint, lineWidth: CGFloat, scale: CGFloat,
                                  in ctx: CGContext) {
        guard let head = arrowHead(from: s, to: e, lineWidth: lineWidth, scale: scale) else { return }
        // Shaft stops at the head's base.
        ctx.move(to: s)
        ctx.addLine(to: head.base)
        ctx.strokePath()
        ctx.move(to: e)
        ctx.addLine(to: head.left)
        ctx.addLine(to: head.right)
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
                                    textColor: CGColor, scale: CGFloat, in ctx: CGContext) {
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
        ctx.setFillColor(textColor)
        TextLayout(string, fontSize: fontSize).draw(at: CGPoint(x: box.minX + pad, y: box.minY + pad), in: ctx)
    }
}
