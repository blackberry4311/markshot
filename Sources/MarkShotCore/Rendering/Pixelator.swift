import CoreGraphics

public enum Pixelator {
    public static func blockSize(scale: CGFloat) -> Int {
        max(4, Int(8 * scale))
    }

    /// Replaces `rect` (image pixels, y-down, clamped to the image) with block averages.
    /// Blocks are aligned to the rect's origin. Returns an image the same size as the input.
    public static func pixelate(_ image: CGImage, rect: CGRect, blockSize: Int) -> CGImage {
        let w = image.width, h = image.height
        let bounds = CGRect(x: 0, y: 0, width: w, height: h)
        let r = rect.standardized.intersection(bounds).integral.intersection(bounds)
        guard !r.isNull, r.width >= 1, r.height >= 1, blockSize > 0 else { return image }
        guard let ctx = CGContext(
            data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpace(name: CGColorSpace.sRGB)!,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return image }
        ctx.draw(image, in: bounds)
        guard let base = ctx.data?.assumingMemoryBound(to: UInt8.self) else { return image }
        let stride = ctx.bytesPerRow
        // Bitmap memory is top row first, matching y-down image coordinates.
        let x0 = Int(r.minX), x1 = Int(r.maxX), y0 = Int(r.minY), y1 = Int(r.maxY)
        var by = y0
        while by < y1 {
            let bh = min(blockSize, y1 - by)
            var bx = x0
            while bx < x1 {
                let bw = min(blockSize, x1 - bx)
                var sum = [Int](repeating: 0, count: 4)
                for y in by..<(by + bh) {
                    for x in bx..<(bx + bw) {
                        let o = y * stride + x * 4
                        for c in 0..<4 { sum[c] += Int(base[o + c]) }
                    }
                }
                let n = bw * bh
                let avg = sum.map { UInt8(($0 + n / 2) / n) }
                for y in by..<(by + bh) {
                    for x in bx..<(bx + bw) {
                        let o = y * stride + x * 4
                        for c in 0..<4 { base[o + c] = avg[c] }
                    }
                }
                bx += blockSize
            }
            by += blockSize
        }
        return ctx.makeImage() ?? image
    }
}
