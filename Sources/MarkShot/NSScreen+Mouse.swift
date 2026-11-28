import AppKit

extension NSScreen {
    /// The screen the mouse pointer is on, else the main screen.
    static var underMouse: NSScreen? {
        let mouse = NSEvent.mouseLocation
        // Closed rect: the pointer can rest on a screen's bottom row or right column, which `NSMouseInRect`
        // leaves out.
        return screens.first {
            mouse.x >= $0.frame.minX && mouse.x <= $0.frame.maxX && mouse.y >= $0.frame.minY && mouse.y <= $0.frame.maxY
        } ?? main
    }

    /// The display ID, which stays the same while the screen is connected (unlike the `NSScreen` object).
    var displayID: CGDirectDisplayID? {
        (deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value
    }
}
