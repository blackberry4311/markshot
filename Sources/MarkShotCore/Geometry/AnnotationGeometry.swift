import CoreGraphics
import CoreText
import Foundation

public enum Handle: Hashable, CaseIterable {
    case start, end, topLeft, topRight, bottomLeft, bottomRight, tail
}

extension Annotation {
    static let stepDiameterPoints: CGFloat = 28

    /// Bounding box in image pixels.
    public func bounds(scale: CGFloat) -> CGRect {
        switch kind {
        case .arrow(let s, let e), .line(let s, let e):
            return Self.box(s, e).insetBy(dx: -style.width.points * scale / 2, dy: -style.width.points * scale / 2)
        case .rect(let r), .ellipse(let r), .highlight(let r), .pixelate(let r):
            return r.standardized
        case .text(let origin, let string):
            let size = Self.textSize(string, fontSize: style.fontSize * scale)
            return CGRect(origin: origin, size: size)
        case .callout(let box, let tail, _):
            return box.standardized.union(CGRect(origin: tail, size: .zero))
        case .step(let c, _):
            let d = Self.stepDiameterPoints * scale
            return CGRect(x: c.x - d / 2, y: c.y - d / 2, width: d, height: d)
        }
    }

    public func hitTest(_ p: CGPoint, tolerance: CGFloat, scale: CGFloat) -> Bool {
        switch kind {
        case .arrow(let s, let e), .line(let s, let e):
            return Self.distance(from: p, toSegment: s, e) <= tolerance + style.width.points * scale / 2
        default:
            return bounds(scale: scale).insetBy(dx: -tolerance, dy: -tolerance).contains(p)
        }
    }

    public func handles(scale: CGFloat) -> [Handle: CGPoint] {
        switch kind {
        case .arrow(let s, let e), .line(let s, let e):
            return [.start: s, .end: e]
        case .rect(let r), .ellipse(let r), .highlight(let r), .pixelate(let r):
            return Self.corners(r)
        case .callout(let box, let tail, _):
            var h = Self.corners(box)
            h[.tail] = tail
            return h
        case .text, .step:
            return [:]
        }
    }

    public func moved(by d: CGVector) -> Annotation {
        func m(_ p: CGPoint) -> CGPoint { CGPoint(x: p.x + d.dx, y: p.y + d.dy) }
        func m(_ r: CGRect) -> CGRect { r.offsetBy(dx: d.dx, dy: d.dy) }
        var copy = self
        switch kind {
        case .arrow(let s, let e): copy.kind = .arrow(start: m(s), end: m(e))
        case .line(let s, let e): copy.kind = .line(start: m(s), end: m(e))
        case .rect(let r): copy.kind = .rect(m(r))
        case .ellipse(let r): copy.kind = .ellipse(m(r))
        case .highlight(let r): copy.kind = .highlight(m(r))
        case .pixelate(let r): copy.kind = .pixelate(m(r))
        case .text(let o, let s): copy.kind = .text(origin: m(o), string: s)
        case .callout(let b, let t, let s): copy.kind = .callout(box: m(b), tail: m(t), string: s)
        case .step(let c, let n): copy.kind = .step(center: m(c), number: n)
        }
        return copy
    }

    /// Drags a handle to `p`. Handles that don't apply to this kind are ignored.
    public func resized(_ h: Handle, to p: CGPoint) -> Annotation {
        var copy = self
        switch kind {
        case .arrow(let s, let e):
            if h == .start { copy.kind = .arrow(start: p, end: e) }
            else if h == .end { copy.kind = .arrow(start: s, end: p) }
        case .line(let s, let e):
            if h == .start { copy.kind = .line(start: p, end: e) }
            else if h == .end { copy.kind = .line(start: s, end: p) }
        case .rect(let r): copy.kind = .rect(Self.resize(r, h, p))
        case .ellipse(let r): copy.kind = .ellipse(Self.resize(r, h, p))
        case .highlight(let r): copy.kind = .highlight(Self.resize(r, h, p))
        case .pixelate(let r): copy.kind = .pixelate(Self.resize(r, h, p))
        case .callout(let b, let t, let s):
            if h == .tail { copy.kind = .callout(box: b, tail: p, string: s) }
            else { copy.kind = .callout(box: Self.resize(b, h, p), tail: t, string: s) }
        case .text, .step:
            break
        }
        return copy
    }

    // MARK: - Helpers

    private static func box(_ a: CGPoint, _ b: CGPoint) -> CGRect {
        CGRect(x: min(a.x, b.x), y: min(a.y, b.y), width: abs(a.x - b.x), height: abs(a.y - b.y))
    }

    private static func corners(_ rect: CGRect) -> [Handle: CGPoint] {
        let r = rect.standardized
        return [
            .topLeft: CGPoint(x: r.minX, y: r.minY),
            .topRight: CGPoint(x: r.maxX, y: r.minY),
            .bottomLeft: CGPoint(x: r.minX, y: r.maxY),
            .bottomRight: CGPoint(x: r.maxX, y: r.maxY),
        ]
    }

    /// Moves the dragged corner to `p`, keeps the opposite corner fixed, returns a positive-size rect.
    private static func resize(_ rect: CGRect, _ h: Handle, _ p: CGPoint) -> CGRect {
        let r = rect.standardized
        let opposite: CGPoint
        switch h {
        case .topLeft: opposite = CGPoint(x: r.maxX, y: r.maxY)
        case .topRight: opposite = CGPoint(x: r.minX, y: r.maxY)
        case .bottomLeft: opposite = CGPoint(x: r.maxX, y: r.minY)
        case .bottomRight: opposite = CGPoint(x: r.minX, y: r.minY)
        default: return rect
        }
        return box(opposite, p)
    }

    private static func distance(from p: CGPoint, toSegment a: CGPoint, _ b: CGPoint) -> CGFloat {
        let dx = b.x - a.x, dy = b.y - a.y
        let len2 = dx * dx + dy * dy
        guard len2 > 0 else { return hypot(p.x - a.x, p.y - a.y) }
        let t = max(0, min(1, ((p.x - a.x) * dx + (p.y - a.y) * dy) / len2))
        return hypot(p.x - (a.x + t * dx), p.y - (a.y + t * dy))
    }

    /// Measures multi-line text with CoreText in the bold system font. Empty text gets a one-line, narrow box.
    static func textSize(_ string: String, fontSize: CGFloat) -> CGSize {
        let font = CTFontCreateUIFontForLanguage(.emphasizedSystem, fontSize, nil)
            ?? CTFontCreateWithName("Helvetica-Bold" as CFString, fontSize, nil)
        let attrs: [NSAttributedString.Key: Any] = [NSAttributedString.Key(kCTFontAttributeName as String): font]
        let lines = string.components(separatedBy: "\n")
        var width: CGFloat = 0
        var height: CGFloat = 0
        // Per-line height comes from font metrics so empty lines still occupy a full line.
        let lineHeight = CTFontGetAscent(font) + CTFontGetDescent(font) + CTFontGetLeading(font)
        for line in lines {
            let ctLine = CTLineCreateWithAttributedString(NSAttributedString(string: line, attributes: attrs))
            width = max(width, CGFloat(CTLineGetTypographicBounds(ctLine, nil, nil, nil)))
            height += lineHeight
        }
        if string.isEmpty { width = fontSize / 2 }
        return CGSize(width: width, height: height)
    }
}

extension MarkupDocument {
    /// Id of the last-added (topmost) annotation hit at `p` (image pixels).
    public func topmostAnnotation(at p: CGPoint, tolerance: CGFloat) -> UUID? {
        annotations.last { $0.hitTest(p, tolerance: tolerance, scale: scale) }?.id
    }
}
