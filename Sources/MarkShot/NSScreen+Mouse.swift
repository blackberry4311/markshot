import AppKit

extension NSScreen {
    /// The screen the mouse pointer is on, else the main screen.
    static var underMouse: NSScreen? {
        let mouse = NSEvent.mouseLocation
        return screens.first { NSMouseInRect(mouse, $0.frame, false) } ?? main
    }

    /// The display ID, which stays the same while the screen is connected (unlike the `NSScreen` object).
    var displayID: CGDirectDisplayID? {
        (deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value
    }
}
