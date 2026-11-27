import CoreGraphics

/// Keeps a moved annotation on the image (or crop).
public enum MoveClamp {
    /// Clamp `delta` so `bounds.offsetBy(delta)` keeps at least `min(minVisible, bounds.width/height)` overlap with `area` on each axis.
    /// The required overlap is also capped at the area's size on that axis, so a range always exists. A move never
    /// pushes the bounds further out than they already are, so bounds that start outside the range do not jump.
    public static func clamp(_ delta: CGVector, bounds: CGRect, within area: CGRect, minVisible: CGFloat) -> CGVector {
        CGVector(
            dx: clamp(delta.dx, min: bounds.minX, size: bounds.width, areaMin: area.minX, areaSize: area.width,
                      minVisible: minVisible),
            dy: clamp(delta.dy, min: bounds.minY, size: bounds.height, areaMin: area.minY, areaSize: area.height,
                      minVisible: minVisible))
    }

    /// Clamp a move of `annotation` by `delta`: the box clamp above first, then, for kinds drawn as a thin outline
    /// (lines, arrows, ellipses, pen strokes), keep at least `min(minVisible, outline length, area's shorter side)` of the
    /// outline itself on `area`. A box corner on the area isn't enough for those: the segment or curve may not
    /// pass through it, leaving the annotation invisible (and a line or arrow impossible to click).
    ///
    /// When the box-clamped move leaves too little outline visible, the move is shortened along the drag
    /// direction, then slid along each axis from there, and the candidate nearest the requested move wins.
    /// The result depends only on the snapshot and `delta`, so dragging past the limit doesn't jitter.
    /// An outline that already shows too little (e.g. after a crop) is never pushed further out: the amount
    /// it shows at the start becomes the limit, and the move still slides along the free axis.
    public static func clamp(_ delta: CGVector, annotation: Annotation, within area: CGRect, minVisible: CGFloat,
                             scale: CGFloat) -> CGVector {
        let boxed = clamp(delta, bounds: annotation.bounds(scale: scale), within: area, minVisible: minVisible)
        guard let outline = outline(of: annotation) else { return boxed }
        let needed = Swift.max(0, Swift.min(minVisible, length(outline), area.width, area.height)) - 1e-6
        let shownAtStart = visibleLength(outline, in: area)
        func shown(_ d: CGVector) -> CGFloat { visibleLength(outline.map { $0.offset(by: d) }, in: area) }

        // An outline already showing less than needed (e.g. after a crop) must keep at least what it shows now.
        // The start itself is then valid, so the same shorten-and-slide search applies.
        let threshold = Swift.min(needed, shownAtStart)
        if shown(boxed) >= threshold { return boxed }
        func valid(_ d: CGVector) -> Bool { shown(d) >= threshold }
        let along = furthestValid(from: .zero, toward: boxed, valid: valid)
        let candidates = [
            along,
            furthestValid(from: along, toward: CGVector(dx: boxed.dx, dy: along.dy), valid: valid),
            furthestValid(from: along, toward: CGVector(dx: along.dx, dy: boxed.dy), valid: valid),
        ]
        return candidates.min { distance($0, boxed) < distance($1, boxed) } ?? along
    }

    // MARK: - Outline geometry

    /// Points of the drawn outline as a polyline, for kinds where the box says little about what is visible.
    static func outline(of annotation: Annotation) -> [CGPoint]? {
        switch annotation.kind {
        case .arrow(let s, let e), .line(let s, let e):
            return [s, e]
        case .stroke(let points) where points.count > 1:
            return points
        case .ellipse(let rect):
            let r = rect.standardized
            let n = 96
            return (0...n).map { i in
                let a = CGFloat(i) / CGFloat(n) * 2 * .pi
                return CGPoint(x: r.midX + r.width / 2 * cos(a), y: r.midY + r.height / 2 * sin(a))
            }
        default:
            return nil
        }
    }

    static func length(_ polyline: [CGPoint]) -> CGFloat {
        zip(polyline, polyline.dropFirst()).reduce(0) { $0 + hypot($1.1.x - $1.0.x, $1.1.y - $1.0.y) }
    }

    /// Length of the polyline inside `area` (edges count as inside).
    static func visibleLength(_ polyline: [CGPoint], in area: CGRect) -> CGFloat {
        zip(polyline, polyline.dropFirst()).reduce(0) { total, seg in
            total + clippedLength(seg.0, seg.1, to: area)
        }
    }

    /// Liang–Barsky: length of segment a→b inside `r`.
    private static func clippedLength(_ a: CGPoint, _ b: CGPoint, to r: CGRect) -> CGFloat {
        let dx = b.x - a.x, dy = b.y - a.y
        var t0: CGFloat = 0, t1: CGFloat = 1
        for (p, q) in [(-dx, a.x - r.minX), (dx, r.maxX - a.x), (-dy, a.y - r.minY), (dy, r.maxY - a.y)] {
            if p == 0 {
                if q < 0 { return 0 }
            } else {
                let t = q / p
                if p < 0 { t0 = Swift.max(t0, t) } else { t1 = Swift.min(t1, t) }
                if t0 > t1 { return 0 }
            }
        }
        return (t1 - t0) * hypot(dx, dy)
    }

    /// The point furthest along `start`→`target` that is still valid (`start` must be valid). Scans in steps
    /// (validity need not be one interval for a curve), then bisects the step where it stops being valid.
    private static func furthestValid(from start: CGVector, toward target: CGVector,
                                      valid: (CGVector) -> Bool) -> CGVector {
        func at(_ t: CGFloat) -> CGVector {
            CGVector(dx: start.dx + (target.dx - start.dx) * t, dy: start.dy + (target.dy - start.dy) * t)
        }
        if valid(target) { return target }
        let steps = 64
        var good: CGFloat = 0
        var bad: CGFloat = 1
        for i in 1...steps {
            let t = CGFloat(i) / CGFloat(steps)
            if valid(at(t)) { good = t } else { bad = t; break }
        }
        for _ in 0..<24 {
            let mid = (good + bad) / 2
            if valid(at(mid)) { good = mid } else { bad = mid }
        }
        return at(good)
    }

    private static func distance(_ a: CGVector, _ b: CGVector) -> CGFloat {
        hypot(a.dx - b.dx, a.dy - b.dy)
    }

    private static func clamp(_ d: CGFloat, min start: CGFloat, size: CGFloat, areaMin: CGFloat, areaSize: CGFloat,
                              minVisible: CGFloat) -> CGFloat {
        let overlap = Swift.max(0, Swift.min(minVisible, size, areaSize))
        let lower = Swift.min(areaMin + overlap - size, start)
        let upper = Swift.max(areaMin + areaSize - overlap, start)
        return Swift.min(Swift.max(start + d, lower), upper) - start
    }
}

private extension CGPoint {
    func offset(by d: CGVector) -> CGPoint { CGPoint(x: x + d.dx, y: y + d.dy) }
}
