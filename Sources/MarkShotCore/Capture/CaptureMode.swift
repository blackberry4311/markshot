import Foundation

public enum CaptureMode: CaseIterable, Sendable {
    case region, window, fullScreen

    public var title: String {
        switch self {
        case .region: return "Capture Region"
        case .window: return "Capture Window"
        case .fullScreen: return "Capture Full Screen"
        }
    }

    /// Arguments for `/usr/sbin/screencapture`, writing to `output`. `display` (Full Screen only) is the
    /// display's 1-based position in the active display list (`ScreencaptureDisplay.index`); nil captures the
    /// main display.
    public func arguments(output: URL, display: Int? = nil) -> [String] {
        switch self {
        case .region: return ["-i", "-s", output.path]
        case .window: return ["-i", "-w", "-o", output.path]
        case .fullScreen:
            if let display, display >= 1 { return ["-D", String(display), output.path] }
            return ["-m", output.path]
        }
    }
}

/// How `screencapture -D` numbers displays: 1 for the first display of the active display list
/// (`CGGetActiveDisplayList`, the main display first), 2 for the next, and so on.
public enum ScreencaptureDisplay {
    /// The `-D` number of display `id`, or nil when it isn't in `activeDisplays` (then capture the main one).
    public static func index(of id: UInt32, activeDisplays: [UInt32]) -> Int? {
        activeDisplays.firstIndex(of: id).map { $0 + 1 }
    }
}
