import Foundation

/// The temporary PNGs `ScreenCapturer` writes. An editor deletes its own on close or quit; a run that
/// crashed or was killed leaves them behind, so the app sweeps them at launch.
public enum TempCaptures {
    /// File name prefix of every capture (`markshot-<UUID>.png`).
    public static let prefix = "markshot-"

    /// Deletes the regular files named `markshot-*.png` directly in `directory` (not in subdirectories)
    /// and returns how many were deleted. A missing directory or an undeletable file is skipped, and so is a
    /// symbolic link, which is never followed. (`contentsOfDirectory` lists one level only.)
    @discardableResult
    public static func removeStale(in directory: URL) -> Int {
        let fm = FileManager.default
        guard let urls = try? fm.contentsOfDirectory(at: directory, includingPropertiesForKeys: [.isRegularFileKey])
        else { return 0 }
        var removed = 0
        for url in urls where isCaptureName(url) {
            guard (try? url.resourceValues(forKeys: [.isRegularFileKey]))?.isRegularFile == true else { continue }
            if (try? fm.removeItem(at: url)) != nil { removed += 1 }
        }
        return removed
    }

    /// Whether `url` is a capture's own file: named `markshot-*.png` and directly in the temporary directory
    /// `ScreenCapturer` writes to. Only such a file is deleted when it fails to load; a file opened with
    /// Open Image… elsewhere never is.
    public static func isCapture(_ url: URL) -> Bool {
        isCapture(url, in: FileManager.default.temporaryDirectory)
    }

    static func isCapture(_ url: URL, in directory: URL) -> Bool {
        guard url.isFileURL, isCaptureName(url) else { return false }
        let parent = url.deletingLastPathComponent().resolvingSymlinksInPath().standardizedFileURL.path
        return parent == directory.resolvingSymlinksInPath().standardizedFileURL.path
    }

    private static func isCaptureName(_ url: URL) -> Bool {
        url.lastPathComponent.hasPrefix(prefix) && url.pathExtension == "png"
    }
}
