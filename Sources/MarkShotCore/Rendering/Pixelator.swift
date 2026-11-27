import CoreGraphics

public enum Pixelator {
    /// 14 pt blocks: large enough that small UI text is neither readable nor recoverable.
    public static func blockSize(scale: CGFloat) -> Int {
        max(4, Int(14 * scale))
    }

    /// `rect` (image pixels, y-down) clamped to the image and made integral; nil if nothing is left.
    static func clampedRect(_ rect: CGRect, imageWidth w: Int, imageHeight h: Int) -> CGRect? {
        let bounds = CGRect(x: 0, y: 0, width: w, height: h)
        let r = rect.standardized.intersection(bounds).integral.intersection(bounds)
        guard !r.isNull, r.width >= 1, r.height >= 1 else { return nil }
        return r
    }

    /// Pixelates only the part of `image` under `rect` (image pixels, y-down, clamped to the image).
    /// Returns the pixelated tile and the clamped integral rect it covers, or nil if the rect is empty.
    /// Blocks are aligned to the image origin, so they do not shift as the rect moves; blocks cut by the
    /// rect's edges are averaged over their visible part. Cost is proportional to the rect, not the image.
    public static func pixelatedTile(_ image: CGImage, rect: CGRect, blockSize: Int) -> (image: CGImage, rect: CGRect)? {
        guard blockSize > 0, let r = clampedRect(rect, imageWidth: image.width, imageHeight: image.height) else {
            return nil
        }
        let tw = Int(r.width), th = Int(r.height)
        guard let ctx = CGContext(
            data: nil, width: tw, height: th, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpace(name: CGColorSpace.sRGB)!,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        if let crop = image.cropping(to: r) {  // CGImage cropping is in pixels, top-left origin
            ctx.draw(crop, in: CGRect(x: 0, y: 0, width: tw, height: th))
        } else {
            // Shift the whole image so the rect lands on the tile; drawing is clipped to the tile.
            ctx.draw(image, in: CGRect(x: -r.minX, y: r.maxY - CGFloat(image.height),
                                       width: CGFloat(image.width), height: CGFloat(image.height)))
        }
        guard let base = ctx.data?.assumingMemoryBound(to: UInt8.self) else { return nil }
        let stride = ctx.bytesPerRow
        // Tile memory is top row first, matching y-down coordinates; tile (0,0) is image (ox, oy).
        let ox = Int(r.minX), oy = Int(r.minY)
        var by = 0
        while by < th {
            let bh = min(blockSize - (oy + by) % blockSize, th - by)
            var bx = 0
            while bx < tw {
                let bw = min(blockSize - (ox + bx) % blockSize, tw - bx)
                var s0 = 0, s1 = 0, s2 = 0, s3 = 0
                for y in by..<(by + bh) {
                    var o = y * stride + bx * 4
                    for _ in 0..<bw {
                        s0 += Int(base[o]); s1 += Int(base[o + 1]); s2 += Int(base[o + 2]); s3 += Int(base[o + 3])
                        o += 4
                    }
                }
                let n = bw * bh
                let a0 = UInt8((s0 + n / 2) / n), a1 = UInt8((s1 + n / 2) / n)
                let a2 = UInt8((s2 + n / 2) / n), a3 = UInt8((s3 + n / 2) / n)
                for y in by..<(by + bh) {
                    var o = y * stride + bx * 4
                    for _ in 0..<bw {
                        base[o] = a0; base[o + 1] = a1; base[o + 2] = a2; base[o + 3] = a3
                        o += 4
                    }
                }
                bx += bw
            }
            by += bh
        }
        guard let tile = ctx.makeImage() else { return nil }
        return (tile, r)
    }

    /// Replaces `rect` (image pixels, y-down, clamped to the image) with block averages.
    /// Blocks are aligned to the image origin. Returns an image the same size as the input.
    public static func pixelate(_ image: CGImage, rect: CGRect, blockSize: Int) -> CGImage {
        guard let (tile, r) = pixelatedTile(image, rect: rect, blockSize: blockSize) else { return image }
        let w = image.width, h = image.height
        guard let ctx = CGContext(
            data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpace(name: CGColorSpace.sRGB)!,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return image }
        ctx.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
        ctx.draw(tile, in: tileRectInYUp(r, imageHeight: h))
        return ctx.makeImage() ?? image
    }

    /// The y-up (unflipped bitmap) rect for a y-down image rect.
    static func tileRectInYUp(_ r: CGRect, imageHeight h: Int) -> CGRect {
        CGRect(x: r.minX, y: CGFloat(h) - r.maxY, width: r.width, height: r.height)
    }
}
