import CoreGraphics

/// The smoothed path a pen stroke is drawn along.
public enum StrokePath {
    /// One point: an empty path (the caller draws a dot). Two: a straight segment. More: quadratic curves
    /// through the midpoints of consecutive points, each point acting as a control point, ending in a
    /// straight line to the last point.
    public static func path(_ points: [CGPoint]) -> CGPath {
        let path = CGMutablePath()
        guard points.count > 1 else { return path }
        path.move(to: points[0])
        guard points.count > 2 else {
            path.addLine(to: points[1])
            return path
        }
        for i in 0..<(points.count - 1) {
            let mid = CGPoint(x: (points[i].x + points[i + 1].x) / 2, y: (points[i].y + points[i + 1].y) / 2)
            path.addQuadCurve(to: mid, control: points[i])
        }
        path.addLine(to: points[points.count - 1])
        return path
    }
}
