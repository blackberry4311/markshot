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
        case .stroke(let points):
            let half = style.width.points * scale / 2
            return Self.box(points).insetBy(dx: -half, dy: -half)
        }
    }

    public func hitTest(_ p: CGPoint, tolerance: CGFloat, scale: CGFloat) -> Bool {
        switch kind {
        case .arrow(let s, let e), .line(let s, let e):
            return Self.distance(from: p, toSegment: s, e) <= tolerance + style.width.points * scale / 2
        case .stroke(let points):
            let reach = tolerance + style.width.points * scale / 2
            guard points.count > 1 else { return points.first.map { hypot(p.x - $0.x, p.y - $0.y) <= reach } ?? false }
            // The ink is the smoothed curve, which cuts inside the polyline at corners.
            return StrokePath.path(points)
                .copy(strokingWithWidth: 2 * reach, lineCap: .round, lineJoin: .round, miterLimit: 10)
                .contains(p)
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
        case .text, .step, .stroke:
            return [:]
        }
    }

    /// The handle within `tolerance` (per axis) of `p`, nearest first; nil if none. With `visible`, handles
    /// outside it (edges included as inside) are ignored, so a handle hidden by the crop can't be grabbed.
    public func handle(at p: CGPoint, tolerance: CGFloat, scale: CGFloat, within visible: CGRect? = nil) -> Handle? {
        handles(scale: scale)
            .filter { abs($0.value.x - p.x) <= tolerance && abs($0.value.y - p.y) <= tolerance }
            .filter { h in
                guard let v = visible else { return true }
                return h.value.x >= v.minX && h.value.x <= v.maxX && h.value.y >= v.minY && h.value.y <= v.maxY
            }
            .min { hypot($0.value.x - p.x, $0.value.y - p.y) < hypot($1.value.x - p.x, $1.value.y - p.y) }?
            .key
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
        case .stroke(let points): copy.kind = .stroke(points: points.map(m))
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
        case .text, .step, .stroke:
            break
        }
        return copy
    }

    // MARK: - Helpers

    private static func box(_ a: CGPoint, _ b: CGPoint) -> CGRect {
        CGRect(x: min(a.x, b.x), y: min(a.y, b.y), width: abs(a.x - b.x), height: abs(a.y - b.y))
    }

    /// The smallest rect holding every point; zero-size at the origin for none.
    static func box(_ points: [CGPoint]) -> CGRect {
        guard let first = points.first else { return .zero }
        return points.dropFirst().reduce(CGRect(origin: first, size: .zero)) {
            $0.union(CGRect(origin: $1, size: .zero))
        }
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

    /// Measures multi-line text; layout is shared with the renderer via `TextLayout`.
    static func textSize(_ string: String, fontSize: CGFloat) -> CGSize {
        TextLayout(string, fontSize: fontSize).size
    }
}

extension MarkupDocument {
    /// Id of the last-added (topmost) annotation hit at `p` (image pixels).
    public func topmostAnnotation(at p: CGPoint, tolerance: CGFloat) -> UUID? {
        annotations.last { $0.hitTest(p, tolerance: tolerance, scale: scale) }?.id
    }
}
