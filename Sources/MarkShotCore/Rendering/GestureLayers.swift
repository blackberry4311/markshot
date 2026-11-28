import Foundation

/// How the canvas can draw a drag cheaply: everything that doesn't change during the drag is rendered once
/// into a snapshot, and each mouse move draws only the shape being drawn, moved or resized, plus the shapes
/// above it, on top. The result is pixel-for-pixel what a full redraw would draw (`AnnotationRenderer`).
public enum GestureLayers {
    public struct Plan: Equatable, Sendable {
        /// Leave these out of the snapshot: the edited shape and the shapes above it.
        public let snapshotExcluding: Set<UUID>
        /// Shapes above the edited one, in drawing order, drawn live after it.
        public let liveAbove: [UUID]
    }

    /// - `editedID`: the shape being moved or resized; nil while drawing a new shape or cropping (nothing
    ///   above, the snapshot holds the whole document).
    /// - Nil (draw everything every time, as before) when a pixelate region is drawn or edited: its tile is
    ///   part of the base image, which the snapshot holds; or when `editedID` isn't in `annotations`.
    /// Pixelate regions above the edited shape stay in the snapshot: the renderer applies every pixelate tile
    /// to the base image before any other shape, whatever its place in the list.
    public static func plan(annotations: [Annotation], editedID: UUID?, previewIsPixelate: Bool) -> Plan? {
        if previewIsPixelate { return nil }
        guard let editedID else { return Plan(snapshotExcluding: [], liveAbove: []) }
        guard let index = annotations.firstIndex(where: { $0.id == editedID }) else { return nil }
        if case .pixelate = annotations[index].kind { return nil }
        let above = annotations[(index + 1)...].filter {
            if case .pixelate = $0.kind { return false }
            return true
        }.map(\.id)
        return Plan(snapshotExcluding: Set([editedID] + above), liveAbove: above)
    }
}
