import Foundation
import MarkShotCore

/// The PNG handed to another app by the share picker (editor and thumbnail) or a thumbnail drag-out.
enum ShareFile {
    /// A written share file and the PNG bytes in it.
    struct Written {
        let url: URL
        let png: Data
    }

    /// Writes the flattened PNG (full resolution, as `Exporter.save`) named like a saved screenshot taken at
    /// `capturedAt` into a fresh `markshot-share-<UUID>` temp folder. Returns its URL and the encoded bytes (so a
    /// drag can put them on the pasteboard without reading the file back). The file is never deleted here: the
    /// receiving app may read it after the share or drop has ended; the launch sweep (`TempCaptures.removeStale`)
    /// removes it.
    static func write(_ document: MarkupDocument, capturedAt: Date) throws -> Written {
        let folder = FileManager.default.temporaryDirectory
            .appendingPathComponent("\(TempCaptures.sharePrefix)\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let url = folder.appendingPathComponent(Exporter.defaultFileName(for: capturedAt))
        let png = Exporter.pngData(Exporter.flatten(document, scale: .full), dpi: 72 * document.scale)
        try png.write(to: url, options: .atomic)
        return Written(url: url, png: png)
    }
}
