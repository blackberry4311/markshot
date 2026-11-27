import CoreGraphics
import Foundation

/// One in-progress mouse gesture for a tool. All coordinates are image pixels (top-left origin).
public struct DrawingSession {
    public static let minimumDragSize: CGFloat = 4

    private let tool: Tool
    private let style: AnnotationStyle
    private let start: CGPoint
    private let imageSize: CGSize
    /// The part of the image the user can see and draw in (the applied crop), in image pixels.
    private let bounds: CGRect
    private let scale: CGFloat
    private let nextStepNumber: Int
    private let id = UUID()
    private var current: CGPoint
    /// Pen: the points kept so far, each at least `1 * scale` from the one before.
    private var strokePoints: [CGPoint]
    private var constrained = false

    /// `bounds` is the visible part of the image (the applied crop); nil means the whole image. While the
    /// crop tool is active the canvas shows the whole image, so it passes the whole image there.
    public init(tool: Tool, style: AnnotationStyle, start: CGPoint, imageSize: CGSize, bounds: CGRect? = nil,
                scale: CGFloat, nextStepNumber: Int) {
        self.tool = tool
        self.style = style
        self.start = start
        self.imageSize = imageSize
        self.bounds = bounds ?? CGRect(origin: .zero, size: imageSize)
        self.scale = scale
        self.nextStepNumber = nextStepNumber
        self.current = start
        self.strokePoints = [start]
    }

    public mutating func drag(to p: CGPoint, constrained: Bool) {
        if tool == .pen {
            let q = CGPoint(x: min(max(p.x, area.minX), area.maxX), y: min(max(p.y, area.minY), area.maxY))
            current = q
            if let last = strokePoints.last, hypot(q.x - last.x, q.y - last.y) >= scale { strokePoints.append(q) }
            return
        }
        current = p
        self.constrained = constrained
    }

    /// `bounds` limited to the image, so a shape never leaves the image even if `bounds` were wider.
    private var area: CGRect { bounds.intersection(CGRect(origin: .zero, size: imageSize)) }

    /// Normalized rect from start to the current point, clamped to `bounds` (the visible crop) and the image.
    /// When constrained for rect/ellipse it is a square: the side is the larger drag dimension, capped at the
    /// room left to the visible edge in the drag direction on each axis, so it stays square at the edge.
    public var currentRect: CGRect {
        var end = current
        if constrained, tool == .rect || tool == .ellipse {
            let dx = current.x - start.x, dy = current.y - start.y
            let roomX = dx < 0 ? start.x - area.minX : area.maxX - start.x
            let roomY = dy < 0 ? start.y - area.minY : area.maxY - start.y
            let side = min(max(abs(dx), abs(dy)), max(0, roomX), max(0, roomY))
            end = CGPoint(x: start.x + (dx < 0 ? -side : side), y: start.y + (dy < 0 ? -side : side))
        }
        let rect = CGRect(x: min(start.x, end.x), y: min(start.y, end.y),
                          width: abs(end.x - start.x), height: abs(end.y - start.y))
        return rect.intersection(area)
    }

    /// The crop this drag describes: `currentRect` snapped outward to whole pixels. The canvas shows (and
    /// passes as `bounds`) the whole image while the crop tool is active. Nil ("no crop") when
    /// the drag missed the image, is narrower than `minimumDragSize` on either axis, or covers the whole image.
    public var cropRect: CGRect? {
        let r = currentRect
        guard !r.isNull, r.width >= Self.minimumDragSize, r.height >= Self.minimumDragSize else { return nil }
        let full = CGRect(origin: .zero, size: imageSize)
        let snapped = r.integral.intersection(full)
        return snapped == full ? nil : snapped
    }

    /// Crop tool: the gesture was a click, not a real drag. It is below `minimumDragSize` on either axis or
    /// missed the image, so it should leave the pending crop alone (unlike a drag covering the whole image,
    /// which means "no crop").
    public var isCropClick: Bool {
        let r = currentRect
        return r.isNull || r.width < Self.minimumDragSize || r.height < Self.minimumDragSize
    }

    /// What `finish()` would return right now (including nil below the minimum size). Deliberately an alias
    /// of `finish()`: drag-time call sites read better asking for the preview than "finishing" every frame.
    public var preview: Annotation? { build() }

    public func finish() -> Annotation? { build() }

    private var isTiny: Bool {
        let r = currentRect
        return r.isNull || (r.width < Self.minimumDragSize && r.height < Self.minimumDragSize)
    }

    private func build() -> Annotation? {
        let kind: AnnotationKind
        switch tool {
        case .select, .crop:
            return nil
        case .pen:
            var points = strokePoints
            if points.last != current { points.append(current) }
            kind = .stroke(points: points)
        case .arrow, .line:
            let end = lineEnd
            guard abs(end.x - start.x) >= Self.minimumDragSize || abs(end.y - start.y) >= Self.minimumDragSize else { return nil }
            kind = tool == .arrow ? .arrow(start: start, end: end) : .line(start: start, end: end)
        case .rect:
            guard !isTiny else { return nil }
            kind = .rect(currentRect)
        case .ellipse:
            guard !isTiny else { return nil }
            kind = .ellipse(currentRect)
        case .highlight:
            guard !isTiny else { return nil }
            kind = .highlight(currentRect)
        case .pixelate:
            guard !isTiny else { return nil }
            kind = .pixelate(currentRect)
        case .text:
            kind = .text(origin: start, string: "")
        case .step:
            kind = .step(center: start, number: nextStepNumber)
        case .callout:
            kind = isTiny ? defaultCallout : .callout(box: currentRect, tail: Self.tail(below: currentRect, scale: scale),
                                                      string: "")
        }
        return Annotation(id: id, kind: kind, style: style)
    }

    /// Distance of a callout's tail from its box, in points.
    static let tailGapPoints: CGFloat = 40

    /// The x of a tail above or below `box`: a quarter of the way across.
    private static func tailX(of box: CGRect) -> CGFloat { box.minX + box.width * 0.25 }

    private static func tail(below box: CGRect, scale: CGFloat) -> CGPoint {
        CGPoint(x: tailX(of: box), y: box.maxY + tailGapPoints * scale)
    }

    /// The callout a click creates: a 160×60 pt box at the click, moved (and, in a visible area smaller than
    /// it, shrunk) to lie fully inside `bounds` (the visible crop). The tail goes at the first of below,
    /// above, right, left of the box (40 pt away) that lies inside the area. If none fits, it is the box
    /// centre, which the renderer draws as no tail.
    private var defaultCallout: AnnotationKind {
        let a = area
        let w = min(160 * scale, a.width), h = min(60 * scale, a.height)
        let box = CGRect(x: min(max(start.x, a.minX), a.maxX - w),
                         y: min(max(start.y, a.minY), a.maxY - h), width: w, height: h)
        let gap = Self.tailGapPoints * scale
        let candidates = [
            Self.tail(below: box, scale: scale),
            CGPoint(x: Self.tailX(of: box), y: box.minY - gap),
            CGPoint(x: box.maxX + gap, y: box.midY),
            CGPoint(x: box.minX - gap, y: box.midY),
        ]
        // Inclusive of the far edges, unlike CGRect.contains.
        let tail = candidates.first { $0.x >= a.minX && $0.x <= a.maxX && $0.y >= a.minY && $0.y <= a.maxY }
            ?? CGPoint(x: box.midX, y: box.midY)
        return .callout(box: box, tail: tail, string: "")
    }

    private var lineEnd: CGPoint {
        guard constrained else { return current }
        let dx = current.x - start.x, dy = current.y - start.y
        let length = hypot(dx, dy)
        let step = CGFloat.pi / 4
        let angle = (atan2(dy, dx) / step).rounded() * step
        return CGPoint(x: start.x + length * cos(angle), y: start.y + length * sin(angle))
    }
}
