import Foundation
import MarkShotCore

/// The folder macOS saves screenshots to, which auto-save also uses. The one place that reads it, for the editor
/// and the Settings caption.
enum ScreenshotFolder {
    /// Re-reads `com.apple.screencapture` → `location` (set in macOS's ⇧⌘5 Options) and resolves it with
    /// `ScreenshotLocation`: an existing directory, else `~/Desktop`.
    static func current() -> URL {
        let domain = "com.apple.screencapture" as CFString
        CFPreferencesAppSynchronize(domain)
        let preference = CFPreferencesCopyAppValue("location" as CFString, domain) as? String
        return ScreenshotLocation.resolve(preference: preference,
                                          home: FileManager.default.homeDirectoryForCurrentUser,
                                          isDirectory: { url in
                                              var isDir: ObjCBool = false
                                              return FileManager.default.fileExists(atPath: url.path, isDirectory: &isDir)
                                                  && isDir.boolValue
                                          })
    }
}
