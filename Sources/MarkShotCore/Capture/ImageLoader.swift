import Foundation
import CoreGraphics
import ImageIO
import UniformTypeIdentifiers

public enum ImageLoadError: Error, Equatable {
    case unreadable(URL)
}

public enum ImageLoader {
    /// Loads an image upright (EXIF orientation applied).
    /// Scale: PNG → `round(dpi / 72)` clamped to 1…4, or `fallbackScale` when the PNG has no DPI;
    /// every other format → 1.
    public static func load(_ url: URL, fallbackScale: CGFloat) throws -> (image: CGImage, scale: CGFloat) {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else {
            throw ImageLoadError.unreadable(url)
        }
        let props = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any]
        let storedWidth = (props?[kCGImagePropertyPixelWidth] as? NSNumber)?.intValue ?? 0
        let storedHeight = (props?[kCGImagePropertyPixelHeight] as? NSNumber)?.intValue ?? 0
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceThumbnailMaxPixelSize: max(storedWidth, storedHeight),
        ]
        guard storedWidth > 0, storedHeight > 0,
              let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else {
            throw ImageLoadError.unreadable(url)
        }
        guard CGImageSourceGetType(source) as String? == UTType.png.identifier else {
            return (image, 1)
        }
        if let dpi = (props?[kCGImagePropertyDPIWidth] as? NSNumber)?.doubleValue, dpi > 0 {
            return (image, scale(forDPI: dpi))
        }
        return (image, fallbackScale)
    }

    public static func scale(forDPI dpi: Double) -> CGFloat {
        CGFloat(min(4, max(1, (dpi / 72).rounded())))
    }
}
