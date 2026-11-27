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
}
