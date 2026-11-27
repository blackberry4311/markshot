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

    /// Arguments for `/usr/sbin/screencapture`, writing to `output`.
    public func arguments(output: URL) -> [String] {
        switch self {
        case .region: return ["-i", "-s", output.path]
        case .window: return ["-i", "-w", "-o", output.path]
        case .fullScreen: return ["-m", output.path]
        }
    }
}
