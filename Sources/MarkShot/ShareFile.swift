import Foundation
import MarkShotCore

/// The PNG handed to another app by the share picker (editor and thumbnail) or a thumbnail drag-out.
enum ShareFile {
    /// Writes the flattened PNG (full resolution) named like a saved screenshot taken at `capturedAt` into a fresh
    /// `markshot-share-<UUID>` temp folder and returns its URL. The file is never deleted here: the receiving app
    /// may read it after the share or drop has ended; the launch sweep (`TempCaptures.removeStale`) removes it.
    static func write(_ document: MarkupDocument, capturedAt: Date) throws -> URL {
        let folder = FileManager.default.temporaryDirectory
            .appendingPathComponent("\(TempCaptures.sharePrefix)\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let url = folder.appendingPathComponent(Exporter.defaultFileName(for: capturedAt))
        try Exporter.save(document, to: url)
        return url
    }
}
