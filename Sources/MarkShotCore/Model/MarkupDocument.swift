import CoreGraphics
import Foundation

public struct MarkupDocument: Equatable {
    public let image: CGImage
    public let scale: CGFloat
    public private(set) var annotations: [Annotation]
    /// Crop in image pixels; nil means no crop.
    public var cropRect: CGRect? {
        didSet { if cropRect != oldValue { isDirty = true } }
    }
    public private(set) var isDirty: Bool
    /// The crop at the last copy or save: nil if never exported, `.some(nil)` if exported uncropped.
    public private(set) var exportedCropRect: CGRect??

    public init(image: CGImage, scale: CGFloat) {
        self.image = image
        self.scale = scale
        self.annotations = []
        self.cropRect = nil
        self.isDirty = false
        self.exportedCropRect = nil
    }

    /// Work that would be lost on close: something changed since the last copy or save, and the document
    /// has annotations or a crop, or its crop differs from the one last exported. (A dirty document that is
    /// back to empty and uncropped has nothing to lose, unless what was exported was cropped.)
    public var hasUnsavedWork: Bool {
        isDirty && (!annotations.isEmpty || cropRect != nil || exportedCropChanged)
    }

    private var exportedCropChanged: Bool {
        guard let exported = exportedCropRect else { return false }
        return exported != cropRect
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
        isDirty = true
    }

    /// Replaces by id; no-op if missing. Step numbers stay document-managed.
    public mutating func update(_ a: Annotation) {
        guard let i = annotations.firstIndex(where: { $0.id == a.id }) else { return }
        annotations[i] = a
        renumberSteps()
        isDirty = true
    }

    public mutating func remove(id: UUID) {
        guard let i = annotations.firstIndex(where: { $0.id == id }) else { return }
        annotations.remove(at: i)
        renumberSteps()
        isDirty = true
    }

    public mutating func setCrop(_ rect: CGRect?) {
        cropRect = rect
    }

    public mutating func markExported() {
        isDirty = false
        exportedCropRect = .some(cropRect)
    }

    public func nextStepNumber() -> Int {
        annotations.reduce(1) { count, a in
            if case .step = a.kind { return count + 1 }
            return count
        }
    }

    public static func == (lhs: MarkupDocument, rhs: MarkupDocument) -> Bool {
        lhs.image === rhs.image && lhs.scale == rhs.scale && lhs.annotations == rhs.annotations
            && lhs.cropRect == rhs.cropRect && lhs.isDirty == rhs.isDirty
            && lhs.exportedCropRect == rhs.exportedCropRect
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
