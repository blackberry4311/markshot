import CoreGraphics
import Foundation

/// Text access for text and callout annotations, shared by the renderer and the inline editor.
extension Annotation {
    /// Inset of callout text from the box's top-left, in points.
    public static let calloutPaddingPoints: CGFloat = 10

    /// The string of a text or callout annotation; nil for other kinds.
    public var text: String? {
        switch kind {
        case .text(_, let string), .callout(_, _, let string): return string
        default: return nil
        }
    }

    /// Where the text is laid out, in image pixels: top-left is the text origin, size is the measured text.
    /// Nil for kinds without text.
    public func textFrame(scale: CGFloat) -> CGRect? {
        guard let string = text else { return nil }
        let size = Self.textSize(string, fontSize: style.fontSize * scale)
        switch kind {
        case .text(let origin, _):
            return CGRect(origin: origin, size: size)
        case .callout(let box, _, _):
            let pad = Self.calloutPaddingPoints * scale
            let b = box.standardized
            return CGRect(origin: CGPoint(x: b.minX + pad, y: b.minY + pad), size: size)
        default:
            return nil
        }
    }

    /// A copy with `string` as its text. A callout box grows (never shrinks) to fit the text plus padding;
    /// its top-left and tail stay put. Other kinds are returned unchanged.
    public func withText(_ string: String, scale: CGFloat) -> Annotation {
        var copy = self
        switch kind {
        case .text(let origin, _):
            copy.kind = .text(origin: origin, string: string)
        case .callout(let box, let tail, _):
            let size = Self.textSize(string, fontSize: style.fontSize * scale)
            let pad = Self.calloutPaddingPoints * scale
            let b = box.standardized
            let grown = CGRect(x: b.minX, y: b.minY,
                               width: max(b.width, (size.width + 2 * pad).rounded(.up)),
                               height: max(b.height, (size.height + 2 * pad).rounded(.up)))
            copy.kind = .callout(box: grown, tail: tail, string: string)
        default:
            break
        }
        return copy
    }
}
