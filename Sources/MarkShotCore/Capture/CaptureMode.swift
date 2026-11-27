import Foundation

public enum CaptureMode: CaseIterable, Sendable {
    case region, window, fullScreen

    /// Arguments for `/usr/sbin/screencapture`, writing to `output`.
    public func arguments(output: URL) -> [String] {
        switch self {
        case .region: return ["-i", "-s", "-x", output.path]
        case .window: return ["-i", "-w", "-o", "-x", output.path]
        case .fullScreen: return ["-x", "-m", output.path]
        }
    }
}
