import Foundation
import CoreGraphics
import ImageIO

public enum ImageLoadError: Error, Equatable {
    case unreadable(URL)
}

public enum ImageLoader {
    /// Loads an image; scale is DPIWidth/72 when present, otherwise `fallbackScale`.
    public static func load(_ url: URL, fallbackScale: CGFloat) throws -> (image: CGImage, scale: CGFloat) {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              let image = CGImageSourceCreateImageAtIndex(source, 0, nil) else {
            throw ImageLoadError.unreadable(url)
        }
        let props = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any]
        if let dpi = (props?[kCGImagePropertyDPIWidth] as? NSNumber)?.doubleValue, dpi > 0 {
            return (image, CGFloat(dpi / 72))
        }
        return (image, fallbackScale)
    }
}
