import AppKit
import CoreGraphics
import ImageIO
import UniformTypeIdentifiers

public enum ExportScale { case full, oneX }

public enum Exporter {
    /// Flattens base + annotations, applies the crop, and (for `.oneX`) downscales to point size.
    public static func flatten(_ doc: MarkupDocument, scale: ExportScale) -> CGImage {
        let crop = effectiveCrop(doc)
        let ctx = AnnotationRenderer.makeContext(size: crop.size)
        ctx.translateBy(x: -crop.minX, y: -crop.minY)
        AnnotationRenderer.draw(doc, in: ctx)
        let full = ctx.makeImage()!
        guard scale == .oneX, doc.scale > 1 else { return full }

        let w = max(1, Int((crop.width / doc.scale).rounded()))
        let h = max(1, Int((crop.height / doc.scale).rounded()))
        let out = AnnotationRenderer.makeContext(size: CGSize(width: w, height: h))
        out.interpolationQuality = .high
        // makeContext is flipped; draw the (upright-in-memory) image in plain y-up space.
        out.saveGState()
        out.translateBy(x: 0, y: CGFloat(h))
        out.scaleBy(x: 1, y: -1)
        out.draw(full, in: CGRect(x: 0, y: 0, width: w, height: h))
        out.restoreGState()
        return out.makeImage()!
    }

    public static func pngData(_ image: CGImage, dpi: CGFloat) -> Data {
        let data = NSMutableData()
        let dest = CGImageDestinationCreateWithData(data, UTType.png.identifier as CFString, 1, nil)!
        let props: [CFString: Any] = [kCGImagePropertyDPIWidth: dpi, kCGImagePropertyDPIHeight: dpi]
        CGImageDestinationAddImage(dest, image, props as CFDictionary)
        CGImageDestinationFinalize(dest)
        return data as Data
    }

    /// Puts the flattened image on the pasteboard as PNG and TIFF. Returns whether the PNG was written.
    @discardableResult
    public static func copy(_ doc: MarkupDocument, scale: ExportScale, to pb: NSPasteboard = .general) -> Bool {
        let image = flatten(doc, scale: scale)
        let effectiveScale: CGFloat = (scale == .full) ? doc.scale : 1
        let dpi = 72 * effectiveScale
        let rep = NSBitmapImageRep(cgImage: image)
        rep.size = NSSize(width: CGFloat(image.width) / effectiveScale,
                          height: CGFloat(image.height) / effectiveScale)
        // PNG first: browser paste targets (e.g. Jira Cloud) take the first image type, and want image/png.
        pb.clearContents()
        pb.declareTypes([.png, .tiff], owner: nil)
        let wrotePNG = pb.setData(pngData(image, dpi: dpi), forType: .png)
        if let tiff = rep.tiffRepresentation { pb.setData(tiff, forType: .tiff) }
        return wrotePNG
    }

    public static func save(_ doc: MarkupDocument, to url: URL) throws {
        let data = pngData(flatten(doc, scale: .full), dpi: 72 * doc.scale)
        try data.write(to: url, options: .atomic)
    }

    public static func defaultFileName(for date: Date, timeZone: TimeZone = .current) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = timeZone
        f.dateFormat = "'Screenshot 'yyyy-MM-dd' at 'HH.mm.ss'.png'"
        return f.string(from: date)
    }

    /// The crop actually applied: the document's crop clipped to the image and grown to whole pixels, or the
    /// whole image when there is no crop or it is empty after clipping.
    static func effectiveCrop(_ doc: MarkupDocument) -> CGRect {
        let bounds = CGRect(origin: .zero, size: doc.imageSize)
        guard let c = doc.cropRect else { return bounds }
        let r = c.standardized.intersection(bounds).integral.intersection(bounds)
        return (r.isNull || r.width < 1 || r.height < 1) ? bounds : r
    }
}
