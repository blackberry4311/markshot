import Foundation

/// The temporary PNGs `ScreenCapturer` writes. An editor deletes its own on close or quit; a run that
/// crashed or was killed leaves them behind, so the app sweeps them at launch.
public enum TempCaptures {
    /// File name prefix of every capture (`markshot-<UUID>.png`).
    public static let prefix = "markshot-"

    /// Deletes the regular files named `markshot-*.png` directly in `directory` (not in subdirectories)
    /// and returns how many were deleted. A missing directory or an undeletable file is skipped.
    @discardableResult
    public static func removeStale(in directory: URL) -> Int {
        let fm = FileManager.default
        guard let urls = try? fm.contentsOfDirectory(at: directory, includingPropertiesForKeys: [.isRegularFileKey],
                                                     options: [.skipsSubdirectoryDescendants]) else { return 0 }
        var removed = 0
        for url in urls where isCapture(url) {
            guard (try? url.resourceValues(forKeys: [.isRegularFileKey]))?.isRegularFile == true else { continue }
            if (try? fm.removeItem(at: url)) != nil { removed += 1 }
        }
        return removed
    }

    private static func isCapture(_ url: URL) -> Bool {
        let name = url.lastPathComponent
        return name.hasPrefix(prefix) && url.pathExtension == "png"
    }
}
