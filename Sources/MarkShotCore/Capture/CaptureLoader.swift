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
        _ mode: CaptureMode, display: Int? = nil, capturer: ScreenCapturer, fallbackScale: CGFloat,
        isCapture: (URL) -> Bool = { TempCaptures.isCapture($0) },
        now: () -> Date = Date.init
    ) async throws -> (url: URL, image: CGImage, scale: CGFloat, capturedAt: Date)? {
        let start = now()
        guard let url = try await capturer.capture(mode, display: display) else { return nil }  // cancelled
        do {
            let loaded = try ImageLoader.load(url, fallbackScale: fallbackScale)
            return (url, loaded.image, loaded.scale, captureTime(of: url, start: start, now: now()))
        } catch {
            if isCapture(url) { try? FileManager.default.removeItem(at: url) }
            throw error
        }
    }

    /// When the shot was taken: the creation date of the file `screencapture` wrote (it creates it at the
    /// moment of the shot, after any interactive selection, which can be a second before it returns), else
    /// `now`. A creation date outside `start - 1 s … now` (an odd volume, a clock jump) is not trusted.
    public static func captureTime(of url: URL, start: Date, now: Date) -> Date {
        guard let created = (try? url.resourceValues(forKeys: [.creationDateKey]))?.creationDate,
              created >= start.addingTimeInterval(-1), created <= now else { return now }
        return created
    }
}
