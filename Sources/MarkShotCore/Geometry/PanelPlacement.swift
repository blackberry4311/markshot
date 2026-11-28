import CoreGraphics

/// Where a floating panel opens next to the control that opened it (the colour panel by the custom swatch).
/// AppKit screen coordinates (y up).
public enum PanelPlacement {
    public static let gap: CGFloat = 6

    /// The panel's frame origin: centred under `anchor`, `gap` below it; above it instead when there isn't
    /// room below; then moved (not resized) to lie within `visibleFrame` where possible, the top edge winning.
    public static func origin(panelSize: CGSize, anchor: CGRect, visibleFrame: CGRect) -> CGPoint {
        var x = anchor.midX - panelSize.width / 2
        var y = anchor.minY - gap - panelSize.height
        if y < visibleFrame.minY, anchor.maxY + gap + panelSize.height <= visibleFrame.maxY {
            y = anchor.maxY + gap
        }
        // Left edge wins over right, top over bottom, when the panel is bigger than the screen.
        x = max(min(x, visibleFrame.maxX - panelSize.width), visibleFrame.minX)
        y = min(max(y, visibleFrame.minY), visibleFrame.maxY - panelSize.height)
        return CGPoint(x: x, y: y)
    }
}
