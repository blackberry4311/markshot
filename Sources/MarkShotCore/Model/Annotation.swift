import CoreGraphics
import Foundation

public enum AnnotationKind: Equatable, Sendable {
    case arrow(start: CGPoint, end: CGPoint)
    case line(start: CGPoint, end: CGPoint)
    case rect(CGRect)
    case ellipse(CGRect)
    case highlight(CGRect)
    case pixelate(CGRect)
    case text(origin: CGPoint, string: String)
    case callout(box: CGRect, tail: CGPoint, string: String)
    case step(center: CGPoint, number: Int)
    /// A freehand pen stroke through `points` (image pixels, at least one).
    case stroke(points: [CGPoint])
}

public struct Annotation: Identifiable, Equatable, Sendable {
    public let id: UUID
    public var kind: AnnotationKind
    public var style: AnnotationStyle

    public init(id: UUID = UUID(), kind: AnnotationKind, style: AnnotationStyle) {
        self.id = id
        self.kind = kind
        self.style = style
    }
}
