import Testing
import Foundation
@testable import MarkShotCore

/// Writes the output file it is given, like `screencapture`, and remembers its name.
private final class RecordingRunner: ProcessRunning, @unchecked Sendable {
    private let lock = NSLock()
    private var _outputs: [URL] = []

    var outputs: [URL] { lock.withLock { _outputs } }

    func run(_ executable: URL, _ arguments: [String]) async throws -> Int32 {
        guard let path = arguments.last else { return 1 }
        let url = URL(fileURLWithPath: path)
        lock.withLock { _outputs.append(url) }
        try Data([0]).write(to: url)
        return 0
    }
}

@Suite struct TempCapturesTests {
    private func makeTempDir() throws -> URL {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    @Test func removesOnlyMarkshotCaptures() throws {
        let fm = FileManager.default
        let dir = try makeTempDir(); defer { try? fm.removeItem(at: dir) }
        for name in ["markshot-a.png", "markshot-b.png", "other.png", "markshot-c.txt"] {
            try Data([1]).write(to: dir.appendingPathComponent(name))
        }
        let subdir = dir.appendingPathComponent("markshot-d.png")
        try fm.createDirectory(at: subdir, withIntermediateDirectories: false)
        try Data([1]).write(to: subdir.appendingPathComponent("markshot-e.png"))

        #expect(TempCaptures.removeStale(in: dir) == 2)

        let left = Set(try fm.contentsOfDirectory(atPath: dir.path))
        #expect(left == ["other.png", "markshot-c.txt", "markshot-d.png"])
        #expect(fm.fileExists(atPath: subdir.appendingPathComponent("markshot-e.png").path))
    }

    @Test func missingDirectoryRemovesNothing() {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        #expect(TempCaptures.removeStale(in: dir) == 0)
    }

    @Test func capturerUsesPrefix() async throws {
        let dir = try makeTempDir(); defer { try? FileManager.default.removeItem(at: dir) }
        let runner = RecordingRunner()
        let url = try #require(try await ScreenCapturer(runner: runner, directory: dir).capture(.region))
        #expect(url.lastPathComponent.hasPrefix(TempCaptures.prefix))
        #expect(url.pathExtension == "png")
        #expect(TempCaptures.removeStale(in: dir) == 1)
    }

    /// v0.4 item 3: only a capture's own file (directly in the temp directory, `markshot-*.png`) is
    /// deleted when it fails to load. A file opened with Open Image… is never one.
    @Test func deleteOnlyCaptures() {
        let tmp = FileManager.default.temporaryDirectory
        #expect(TempCaptures.isCapture(tmp.appendingPathComponent("markshot-x.png")))
        #expect(!TempCaptures.isCapture(tmp.appendingPathComponent("other.png")))
        #expect(!TempCaptures.isCapture(tmp.appendingPathComponent("markshot-x.txt")))
        #expect(!TempCaptures.isCapture(tmp.appendingPathComponent("sub").appendingPathComponent("markshot-x.png")))
        #expect(!TempCaptures.isCapture(URL.desktopDirectory.appendingPathComponent("markshot-x.png")))
    }

    /// v0.4 item 10: a `markshot-*.png` symlink is never followed. The sweep skips it (it is not a regular
    /// file), and the file it points to, outside the directory, survives.
    @Test func symlinkTargetSurvives() throws {
        let fm = FileManager.default
        let dir = try makeTempDir(); defer { try? fm.removeItem(at: dir) }
        let outside = try makeTempDir(); defer { try? fm.removeItem(at: outside) }
        let target = outside.appendingPathComponent("markshot-target.png")
        try Data([1]).write(to: target)
        let link = dir.appendingPathComponent("markshot-link.png")
        try fm.createSymbolicLink(at: link, withDestinationURL: target)

        #expect(TempCaptures.removeStale(in: dir) == 0)

        #expect(fm.fileExists(atPath: target.path))
        #expect((try? fm.destinationOfSymbolicLink(atPath: link.path)) == target.path)
    }

    /// v0.5: a real file on disk is recognised, not just a path that doesn't exist.
    @Test func isCaptureWithRealFile() throws {
        let dir = try makeTempDir(); defer { try? FileManager.default.removeItem(at: dir) }
        let file = dir.appendingPathComponent("markshot-x.png")
        try Data([1]).write(to: file)
        #expect(FileManager.default.fileExists(atPath: file.path))
        #expect(TempCaptures.isCapture(file, in: dir))
        #expect(!TempCaptures.isCapture(dir.appendingPathComponent("other.png"), in: dir))
    }

    /// v0.5: the temp directory is often reached through a symlink (/var vs /private/var). A real file
    /// reached through the link counts when the directory is given resolved, and the reverse.
    @Test func isCaptureThroughSymlinkedDirectory() throws {
        let fm = FileManager.default
        let dir = try makeTempDir(); defer { try? fm.removeItem(at: dir) }
        let resolved = dir.resolvingSymlinksInPath()
        let linkParent = try makeTempDir(); defer { try? fm.removeItem(at: linkParent) }
        let link = linkParent.appendingPathComponent("link")
        try fm.createSymbolicLink(at: link, withDestinationURL: resolved)

        let real = resolved.appendingPathComponent("markshot-x.png")
        try Data([1]).write(to: real)
        let viaLink = link.appendingPathComponent("markshot-x.png")
        #expect(fm.fileExists(atPath: viaLink.path))

        #expect(TempCaptures.isCapture(viaLink, in: resolved))
        #expect(TempCaptures.isCapture(real, in: link))
    }

    /// v0.7: share temp directories (`markshot-share-<uuid>/`) are swept recursively; unrelated directories
    /// and symlinks (never followed) are left alone. A `markshot-share-*.png` regular file is a plain capture.
    @Test func removeStaleDeletesShareDirectories() throws {
        let fm = FileManager.default
        let dir = try makeTempDir(); defer { try? fm.removeItem(at: dir) }
        let outside = try makeTempDir(); defer { try? fm.removeItem(at: outside) }

        let share = dir.appendingPathComponent(TempCaptures.sharePrefix + UUID().uuidString)
        try fm.createDirectory(at: share, withIntermediateDirectories: false)
        try Data([1]).write(to: share.appendingPathComponent("Screenshot.png"))
        let unrelated = dir.appendingPathComponent("unrelated")
        try fm.createDirectory(at: unrelated, withIntermediateDirectories: false)
        let link = dir.appendingPathComponent("markshot-share-x")
        try fm.createSymbolicLink(at: link, withDestinationURL: outside)
        let sharePng = dir.appendingPathComponent("markshot-share-y.png")
        try Data([1]).write(to: sharePng)

        #expect(TempCaptures.removeStale(in: dir) == 2)

        #expect(!fm.fileExists(atPath: share.path))
        #expect(!fm.fileExists(atPath: sharePng.path))
        #expect(fm.fileExists(atPath: unrelated.path))
        #expect(fm.fileExists(atPath: outside.path))
        #expect((try? fm.destinationOfSymbolicLink(atPath: link.path)) == outside.path)
    }
}
