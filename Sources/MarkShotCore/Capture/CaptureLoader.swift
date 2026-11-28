import Foundation
import CoreGraphics

public enum CaptureLoader {
    /// Runs the capture and loads the file. Returns nil if the user cancelled. If the file can't be loaded it
    /// is deleted when `isCapture` says it is a capture's own temp file (never any other file), and the load
    /// error is rethrown. A file that loads is kept: the caller's editor owns it from then on.
    /// `isCapture` is injectable so a test can use its own temporary directory.
    /// `capturedAt` is the moment of the shot: see `captureTime(of:now:)`.
    /// The default `isCapture` assumes the capturer writes to the default temp directory; a capturer with a
    /// custom directory keeps its unreadable files (the safe direction).
    public static func captureAndLoad(
        _ mode: CaptureMode, capturer: ScreenCapturer, fallbackScale: CGFloat,
        isCapture: (URL) -> Bool = { TempCaptures.isCapture($0) },
        now: () -> Date = Date.init
    ) async throws -> (url: URL, image: CGImage, scale: CGFloat, capturedAt: Date)? {
        guard let url = try await capturer.capture(mode) else { return nil }  // cancelled
        do {
            let loaded = try ImageLoader.load(url, fallbackScale: fallbackScale)
            return (url, loaded.image, loaded.scale, captureTime(of: url, now: now))
        } catch {
            if isCapture(url) { try? FileManager.default.removeItem(at: url) }
            throw error
        }
    }

    /// When the shot was taken: the creation date of the file `screencapture` wrote (it writes at the moment of
    /// the shot, which for Region and Window can be a second before it returns), else `now()`.
    public static func captureTime(of url: URL, now: () -> Date = Date.init) -> Date {
        (try? url.resourceValues(forKeys: [.creationDateKey]))?.creationDate ?? now()
    }
}
