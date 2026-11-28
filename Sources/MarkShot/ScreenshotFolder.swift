import Foundation
import MarkShotCore

/// The folder macOS saves screenshots to: where MarkShot saves unless a folder is chosen in Settings
/// (`SaveFolder`). The one place that reads it.
enum ScreenshotFolder {
    /// Re-reads `com.apple.screencapture` → `location` (set in macOS's ⇧⌘5 Options) and resolves it with
    /// `ScreenshotLocation`: an existing directory, else `~/Desktop`.
    static func current() -> URL {
        let domain = "com.apple.screencapture" as CFString
        CFPreferencesAppSynchronize(domain)
        let preference = CFPreferencesCopyAppValue("location" as CFString, domain) as? String
        return ScreenshotLocation.resolve(preference: preference,
                                          home: FileManager.default.homeDirectoryForCurrentUser,
                                          isDirectory: isDirectory)
    }

    static func isDirectory(_ url: URL) -> Bool {
        var isDir: ObjCBool = false
        return FileManager.default.fileExists(atPath: url.path, isDirectory: &isDir) && isDir.boolValue
    }
}

/// Where MarkShot saves (auto-save, the thumbnail's auto-save and Save…, the editor's Save…): the folder chosen
/// in Settings (`UserDefaults` key `saveFolderPath`), else the macOS screenshot folder. MarkShot never changes
/// the macOS setting.
enum SaveFolder {
    static let key = "saveFolderPath"

    /// The chosen folder's path, nil for the macOS screenshot folder.
    static var customPath: String? {
        get { UserDefaults.standard.string(forKey: key) }
        set {
            if let newValue { UserDefaults.standard.set(newValue, forKey: key) }
            else { UserDefaults.standard.removeObject(forKey: key) }
        }
    }

    static func resolved() -> SaveLocation.Resolved {
        SaveLocation.resolve(customPath: customPath, fallback: ScreenshotFolder.current(),
                             isDirectory: isPresent)
    }

    /// A directory, or one macOS won't let MarkShot look at yet (a folder under Documents or Desktop before
    /// Files and Folders access is granted): that's a permission problem, which the save itself reports
    /// with the right advice, not a missing folder.
    private static func isPresent(_ url: URL) -> Bool {
        if ScreenshotFolder.isDirectory(url) { return true }
        do {
            _ = try FileManager.default.attributesOfItem(atPath: url.path)
            return false  // there, but not a directory
        } catch {
            return AutoSaveFailure.isNoPermission(error)
        }
    }

    static func current() -> URL { resolved().url }
}
