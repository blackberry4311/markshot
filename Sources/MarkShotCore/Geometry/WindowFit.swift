import CoreGraphics

/// Editor window sizing: the visible image (crop or whole image) at fit zoom, never above actual size,
/// capped so the window takes at most `maxFraction` of the screen's visible frame. Used when the editor
/// opens and after a crop is applied, undone or redone.
public enum WindowFit {
    public static let maxScreenFraction: CGFloat = 0.85

    /// Window content size (canvas plus toolbar) in points.
    /// - Parameters:
    ///   - visible: the shown image area in image pixels.
    ///   - scale: image pixels per point.
    ///   - visibleFrame: the screen's visible frame size.
    ///   - chrome: window frame size minus content size (title bar).
    ///   - toolbarHeight: height of the toolbar above the canvas.
    ///   - minContent: the window's minimum content size (toolbar included).
    public static func contentSize(visible: CGSize, scale: CGFloat, visibleFrame: CGSize, chrome: CGSize,
                                   toolbarHeight: CGFloat, minContent: CGSize,
                                   maxFraction: CGFloat = maxScreenFraction) -> CGSize {
        let point = CGSize(width: visible.width / scale, height: visible.height / scale)
        let maxCanvas = CGSize(width: visibleFrame.width * maxFraction - chrome.width,
                               height: visibleFrame.height * maxFraction - chrome.height - toolbarHeight)
        let factor = min(1, maxCanvas.width / max(point.width, 1), maxCanvas.height / max(point.height, 1))
        return CGSize(width: max(minContent.width, (point.width * factor).rounded()),
                      height: max(minContent.height, (point.height * factor).rounded() + toolbarHeight))
    }

    /// A window frame of `size` whose top-left corner stays where `frame`'s is, then moved (not resized)
    /// so it lies within `visibleFrame` where possible; the top edge wins over the bottom.
    /// AppKit screen coordinates (y up).
    public static func frame(keepingTopLeftOf frame: CGRect, size: CGSize, within visibleFrame: CGRect) -> CGRect {
        var x = frame.minX
        var y = frame.maxY - size.height
        if x + size.width > visibleFrame.maxX { x = visibleFrame.maxX - size.width }
        x = max(x, visibleFrame.minX)
        if y < visibleFrame.minY { y = visibleFrame.minY }
        if y + size.height > visibleFrame.maxY { y = visibleFrame.maxY - size.height }
        return CGRect(x: x, y: y, width: size.width, height: size.height)
    }
}
