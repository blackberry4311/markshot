import CoreGraphics
import Foundation

/// What a copy or save turns into pixels: the annotations and the crop. The image itself never changes.
public struct DocumentContent: Equatable, Sendable {
    public let annotations: [Annotation]
    /// Crop in image pixels; nil means no crop.
    public let cropRect: CGRect?

    public init(_ doc: MarkupDocument) {
        annotations = doc.annotations
        cropRect = doc.cropRect
    }

    /// No annotations and no crop: the untouched image, so nothing would be lost.
    public var isEmpty: Bool { annotations.isEmpty && cropRect == nil }
}

/// Whether closing would lose work. It compares content, not edit history, so undoing or redoing back to
/// what was last copied or saved is clean again.
public enum UnsavedRule {
    /// Empty content is never unsaved. Content never exported is unsaved when it is not empty. Otherwise it is
    /// unsaved when it differs from the content last exported.
    public static func isUnsaved(current: DocumentContent, exported: DocumentContent?) -> Bool {
        guard !current.isEmpty else { return false }
        guard let exported else { return true }
        return current != exported
    }
}
