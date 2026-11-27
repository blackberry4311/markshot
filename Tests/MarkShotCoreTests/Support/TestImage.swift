import CoreGraphics

enum TestImage {
    private static let colorSpace = CGColorSpace(name: CGColorSpace.sRGB)!
    private static let bitmapInfo = CGImageAlphaInfo.premultipliedLast.rawValue

    private static func makeContext(width: Int, height: Int) -> CGContext {
        CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                  space: colorSpace, bitmapInfo: bitmapInfo)!
    }

    static func solid(width: Int, height: Int, r: UInt8, g: UInt8, b: UInt8) -> CGImage {
        let ctx = makeContext(width: width, height: height)
        ctx.setFillColor(red: CGFloat(r) / 255, green: CGFloat(g) / 255, blue: CGFloat(b) / 255, alpha: 1)
        ctx.fill(CGRect(x: 0, y: 0, width: width, height: height))
        return ctx.makeImage()!
    }

    /// Alternating black/white cells; the cell at (0,0) (top-left) is white.
    static func checker(width: Int, height: Int, cell: Int) -> CGImage {
        let ctx = makeContext(width: width, height: height)
        ctx.setFillColor(red: 0, green: 0, blue: 0, alpha: 1)
        ctx.fill(CGRect(x: 0, y: 0, width: width, height: height))
        ctx.setFillColor(red: 1, green: 1, blue: 1, alpha: 1)
        for cy in 0..<((height + cell - 1) / cell) {
            for cx in 0..<((width + cell - 1) / cell) where (cx + cy) % 2 == 0 {
                // cy counts from the top; the context origin is bottom-left.
                let y = height - (cy + 1) * cell
                ctx.fill(CGRect(x: cx * cell, y: y, width: cell, height: cell))
            }
        }
        return ctx.makeImage()!
    }

    /// Reads one pixel as sRGB RGBA8 premultiplied-last, y measured top-down.
    static func pixel(_ image: CGImage, x: Int, y: Int) -> (r: UInt8, g: UInt8, b: UInt8, a: UInt8) {
        let w = image.width, h = image.height
        let ctx = makeContext(width: w, height: h)
        ctx.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
        let bytesPerRow = ctx.bytesPerRow
        let data = ctx.data!.assumingMemoryBound(to: UInt8.self)
        // Bitmap memory is stored top row first.
        let offset = y * bytesPerRow + x * 4
        return (data[offset], data[offset + 1], data[offset + 2], data[offset + 3])
    }
}

extension TestImage {
    typealias RGBA = (r: UInt8, g: UInt8, b: UInt8, a: UInt8)

    /// Bulk read: result[y][x], y top-down.
    static func pixels(_ image: CGImage) -> [[RGBA]] {
        let w = image.width, h = image.height
        let ctx = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0,
                            space: CGColorSpace(name: CGColorSpace.sRGB)!,
                            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        ctx.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
        let data = ctx.data!.assumingMemoryBound(to: UInt8.self)
        return (0..<h).map { y in
            (0..<w).map { x in
                let o = y * ctx.bytesPerRow + x * 4
                return (data[o], data[o + 1], data[o + 2], data[o + 3])
            }
        }
    }
}
