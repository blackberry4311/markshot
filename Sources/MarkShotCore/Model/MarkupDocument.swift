import CoreGraphics
import Foundation

public struct MarkupDocument: Equatable {
    public let image: CGImage
    public let scale: CGFloat
    public private(set) var annotations: [Annotation]
    /// Crop in image pixels; nil means no crop.
    public var cropRect: CGRect?

    public init(image: CGImage, scale: CGFloat) {
        self.image = image
        self.scale = scale
        self.annotations = []
        self.cropRect = nil
    }

    public var imageSize: CGSize { CGSize(width: image.width, height: image.height) }

    /// The part of the image that is shown and exported: the crop, or the whole image.
    public var visibleRect: CGRect { cropRect ?? CGRect(origin: .zero, size: imageSize) }

    public func annotation(id: UUID) -> Annotation? {
        annotations.first { $0.id == id }
    }

    public mutating func add(_ a: Annotation) {
        annotations.append(a)
        renumberSteps()
    }

    /// Replaces by id; no-op if missing. Step numbers stay document-managed.
    public mutating func update(_ a: Annotation) {
        guard let i = annotations.firstIndex(where: { $0.id == a.id }) else { return }
        annotations[i] = a
        renumberSteps()
    }

    public mutating func remove(id: UUID) {
        guard let i = annotations.firstIndex(where: { $0.id == id }) else { return }
        annotations.remove(at: i)
        renumberSteps()
    }

    public func nextStepNumber() -> Int {
        annotations.reduce(1) { count, a in
            if case .step = a.kind { return count + 1 }
            return count
        }
    }

    /// Same image (by identity) and scale, and the same content. Unsaved state lives in the editor, not here.
    public static func == (lhs: MarkupDocument, rhs: MarkupDocument) -> Bool {
        lhs.image === rhs.image && lhs.scale == rhs.scale && lhs.annotations == rhs.annotations
            && lhs.cropRect == rhs.cropRect
    }

    private mutating func renumberSteps() {
        var n = 0
        for i in annotations.indices {
            if case .step(let center, _) = annotations[i].kind {
                n += 1
                annotations[i].kind = .step(center: center, number: n)
            }
        }
    }
}
