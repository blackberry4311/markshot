import Foundation

/// Whether closing an editor saves its image to the screenshot folder.
public enum AutoSaveRule {
    /// Never when the content is already what was last saved to a file. Otherwise a capture is always saved
    /// (even untouched, and even if copied: a copy does not save), and an opened image only once it is edited.
    public static func shouldSave(isCapture: Bool, current: DocumentContent, savedToFile: DocumentContent?) -> Bool {
        if savedToFile == current { return false }
        return isCapture || !current.isEmpty
    }
}

/// Where macOS puts screenshots.
public enum ScreenshotLocation {
    /// `preference` is the raw `location` string of `com.apple.screencapture`. A leading `~` expands against
    /// `home`. A non-empty value naming a directory wins; anything else falls back to `home/Desktop`.
    public static func resolve(preference: String?, home: URL, isDirectory: (URL) -> Bool) -> URL {
        let desktop = home.appendingPathComponent("Desktop")
        guard let preference, !preference.isEmpty else { return desktop }
        let url: URL
        if preference == "~" {
            url = home
        } else if preference.hasPrefix("~/") {
            url = home.appendingPathComponent(String(preference.dropFirst(2)))
        } else {
            url = URL(fileURLWithPath: preference)
        }
        return isDirectory(url) ? url : desktop
    }
}

/// Where MarkShot saves: the folder chosen in Settings, or the macOS screenshot folder.
public enum SaveLocation {
    public struct Resolved: Equatable, Sendable {
        public let url: URL
        /// A folder was chosen but isn't there (unplugged drive, deleted): `url` is the fallback.
        public let customMissing: Bool
    }

    /// `customPath` (nil or empty: none chosen) if it names a directory; otherwise `fallback`, the macOS
    /// screenshot folder, flagged as `customMissing` when a folder had been chosen.
    public static func resolve(customPath: String?, fallback: URL, isDirectory: (URL) -> Bool) -> Resolved {
        guard let customPath, !customPath.isEmpty else { return Resolved(url: fallback, customMissing: false) }
        let custom = URL(fileURLWithPath: (customPath as NSString).expandingTildeInPath, isDirectory: true)
        return isDirectory(custom) ? Resolved(url: custom, customMissing: false)
                                   : Resolved(url: fallback, customMissing: true)
    }
}

/// A file name that does not overwrite an existing file.
public enum UniqueFileName {
    /// `name` itself if free, else ` (2)`, ` (3)`… inserted before the extension.
    public static func url(in directory: URL, name: String, exists: (URL) -> Bool) -> URL {
        let first = directory.appendingPathComponent(name)
        guard exists(first) else { return first }
        let ext = (name as NSString).pathExtension
        let base = (name as NSString).deletingPathExtension
        var n = 2
        while true {
            let candidate = directory.appendingPathComponent(ext.isEmpty ? "\(base) (\(n))" : "\(base) (\(n)).\(ext)")
            if !exists(candidate) { return candidate }
            n += 1
        }
    }
}
