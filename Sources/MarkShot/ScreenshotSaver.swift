import Foundation
import MarkShotCore

/// Saves a document to the save folder (`SaveFolder`: the one chosen in Settings, else the macOS screenshot
/// folder) the way auto-save does: full-resolution PNG (same pixels as
/// ⌘S), named for `capturedAt` (“Screenshot <date> at <time>.png”), with ` (2)`… so nothing is overwritten.
/// Used by the editor's auto-save and by a dismissed floating thumbnail.
enum ScreenshotSaver {
    static func save(_ doc: MarkupDocument, capturedAt: Date) -> Result<URL, AutoSaveFailure> {
        let folder = SaveFolder.current()
        let url = UniqueFileName.url(in: folder, name: Exporter.defaultFileName(for: capturedAt),
                                     exists: { FileManager.default.fileExists(atPath: $0.path) })
        do {
            try Exporter.save(doc, to: url)
        } catch {
            return .failure(AutoSaveFailure(folder: folder, underlying: error))
        }
        return .success(url)
    }
}

/// A failed auto-save: the folder it tried and why it failed.
struct AutoSaveFailure: LocalizedError {
    let folder: URL
    let underlying: Error

    var errorDescription: String? { underlying.localizedDescription }

    /// The reason and, for an auto-save, the folder, for an alert's informative text.
    static func explanation(of error: Error) -> String {
        guard let failure = error as? AutoSaveFailure else { return error.localizedDescription }
        var text = "\(failure.underlying.localizedDescription)\n\nFolder: \(failure.folder.path)"
        if isNoPermission(failure.underlying) {
            text += "\n\nAllow MarkShot in System Settings → Privacy & Security → Files and Folders."
        }
        return text
    }

    /// A write refused for lack of permission (e.g. a denied Desktop/Documents access prompt), also when
    /// it is wrapped as an underlying error.
    static func isNoPermission(_ error: Error) -> Bool {
        let ns = error as NSError
        if ns.domain == NSCocoaErrorDomain && ns.code == CocoaError.fileWriteNoPermission.rawValue { return true }
        if ns.domain == NSPOSIXErrorDomain && (ns.code == Int(EPERM) || ns.code == Int(EACCES)) { return true }
        if let under = ns.userInfo[NSUnderlyingErrorKey] as? Error { return isNoPermission(under) }
        return false
    }
}
