import Foundation

/// The temporary PNGs `ScreenCapturer` writes. An editor deletes its own on close or quit; a run that
/// crashed or was killed leaves them behind, so the app sweeps them at launch.
public enum TempCaptures {
    /// File name prefix of every capture (`markshot-<UUID>.png`).
    public static let prefix = "markshot-"

    /// Name prefix of the per-share temporary directories (`markshot-share-<UUID>/`) holding files handed to
    /// the share sheet.
    public static let sharePrefix = "markshot-share-"

    /// Deletes the regular files named `markshot-*.png` and the directories named `markshot-share-*`
    /// (recursively) directly in `directory`, and returns how many were deleted. A missing directory or an
    /// undeletable entry is skipped, and so is a symbolic link, which is never followed. (`contentsOfDirectory`
    /// lists one level only.)
    @discardableResult
    public static func removeStale(in directory: URL) -> Int {
        let fm = FileManager.default
        guard let urls = try? fm.contentsOfDirectory(at: directory, includingPropertiesForKeys: [.isRegularFileKey, .isDirectoryKey, .isSymbolicLinkKey])
        else { return 0 }
        var removed = 0
        for url in urls {
            guard let values = try? url.resourceValues(forKeys: [.isRegularFileKey, .isDirectoryKey, .isSymbolicLinkKey])
            else { continue }
            let isStale: Bool
            if values.isSymbolicLink == true {
                isStale = false
            } else if values.isRegularFile == true {
                isStale = isCaptureName(url)
            } else {
                isStale = values.isDirectory == true && url.lastPathComponent.hasPrefix(sharePrefix)
            }
            if isStale, (try? fm.removeItem(at: url)) != nil { removed += 1 }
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
