import Testing
import Foundation
@testable import MarkShotCore

/// Writes `bytes` to the output path it is given, like `screencapture`; writes nothing when `bytes` is nil.
private final class WritingRunner: ProcessRunning, @unchecked Sendable {
    private let lock = NSLock()
    private var _outputs: [URL] = []
    let exitCode: Int32
    let bytes: Data?
    /// When set, the written file's creation date is set to this, as if the shot was taken then.
    let creationDate: Date?

    init(exitCode: Int32 = 0, bytes: Data?, creationDate: Date? = nil) {
        self.exitCode = exitCode
        self.bytes = bytes
        self.creationDate = creationDate
    }

    var outputs: [URL] { lock.withLock { _outputs } }

    func run(_ executable: URL, _ arguments: [String]) async throws -> Int32 {
        if let bytes, let path = arguments.last {
            let url = URL(fileURLWithPath: path)
            lock.withLock { _outputs.append(url) }
            try bytes.write(to: url)
            if let creationDate {
                try FileManager.default.setAttributes([.creationDate: creationDate], ofItemAtPath: path)
            }
        }
        return exitCode
    }
}

/// Hands out `times` in order, then repeats the last one.
private final class Clock: @unchecked Sendable {
    private var times: [Date]
    init(times: [Date]) { self.times = times }
    func next() -> Date { times.count > 1 ? times.removeFirst() : times[0] }
}

@Suite struct CaptureLoaderTests {
    private func makeTempDir() throws -> URL {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    @Test func readableCaptureIsKept() async throws {
        let dir = try makeTempDir(); defer { try? FileManager.default.removeItem(at: dir) }
        let png = Exporter.pngData(TestImage.solid(width: 2, height: 2, r: 1, g: 2, b: 3), dpi: 144)
        let capturer = ScreenCapturer(runner: WritingRunner(bytes: png), directory: dir)

        let result = try #require(try await CaptureLoader.captureAndLoad(
            .region, capturer: capturer, fallbackScale: 1,
            isCapture: { TempCaptures.isCapture($0, in: dir) }))

        #expect(FileManager.default.fileExists(atPath: result.url.path))
        #expect(result.image.width == 2)
        #expect(result.scale == 2)
    }

    @Test func captureTimeIsTheFileCreationDate() async throws {
        let dir = try makeTempDir(); defer { try? FileManager.default.removeItem(at: dir) }
        let png = Exporter.pngData(TestImage.solid(width: 2, height: 2, r: 1, g: 2, b: 3), dpi: 144)
        let shot = Date(timeIntervalSince1970: 1_800_000_000)
        let capturer = ScreenCapturer(runner: WritingRunner(bytes: png, creationDate: shot), directory: dir)

        let result = try #require(try await CaptureLoader.captureAndLoad(
            .region, capturer: capturer, fallbackScale: 1,
            isCapture: { TempCaptures.isCapture($0, in: dir) },
            now: Clock(times: [shot.addingTimeInterval(-5), shot.addingTimeInterval(1)]).next))

        #expect(abs(result.capturedAt.timeIntervalSince(shot)) < 1)
    }

    @Test func captureTimeFallsBackToNow() {
        let missing = FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID().uuidString).png")
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        #expect(CaptureLoader.captureTime(of: missing, start: now.addingTimeInterval(-3), now: now) == now)
    }

    @Test func captureTimeOutsideTheCaptureIsNotTrusted() throws {
        let dir = try makeTempDir(); defer { try? FileManager.default.removeItem(at: dir) }
        let url = dir.appendingPathComponent("shot.png")
        try Data("x".utf8).write(to: url)
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let start = now.addingTimeInterval(-3)
        for created in [start.addingTimeInterval(-60), now.addingTimeInterval(60)] {
            try FileManager.default.setAttributes([.creationDate: created], ofItemAtPath: url.path)
            #expect(CaptureLoader.captureTime(of: URL(fileURLWithPath: url.path), start: start, now: now) == now)
        }
        let inside = start.addingTimeInterval(-0.5)
        try FileManager.default.setAttributes([.creationDate: inside], ofItemAtPath: url.path)
        let got = CaptureLoader.captureTime(of: URL(fileURLWithPath: url.path), start: start, now: now)
        #expect(abs(got.timeIntervalSince(inside)) < 0.01)
    }

    @Test func unreadableCaptureIsDeleted() async throws {
        let dir = try makeTempDir(); defer { try? FileManager.default.removeItem(at: dir) }
        let runner = WritingRunner(bytes: Data("not an image".utf8))
        let capturer = ScreenCapturer(runner: runner, directory: dir)

        await #expect(throws: ImageLoadError.self) {
            _ = try await CaptureLoader.captureAndLoad(
                .region, capturer: capturer, fallbackScale: 1,
                isCapture: { TempCaptures.isCapture($0, in: dir) })
        }

        let written = try #require(runner.outputs.first)
        #expect(!FileManager.default.fileExists(atPath: written.path))
    }

    /// A file the predicate doesn't call a capture's own is never deleted, even if it fails to load.
    @Test func unreadableNonCaptureIsKept() async throws {
        let dir = try makeTempDir(); defer { try? FileManager.default.removeItem(at: dir) }
        let runner = WritingRunner(bytes: Data("junk".utf8))
        let capturer = ScreenCapturer(runner: runner, directory: dir)

        await #expect(throws: ImageLoadError.self) {
            _ = try await CaptureLoader.captureAndLoad(.region, capturer: capturer, fallbackScale: 1,
                                                       isCapture: { _ in false })
        }
        #expect(FileManager.default.fileExists(atPath: try #require(runner.outputs.first).path))
    }

    @Test func cancelledCaptureReturnsNil() async throws {
        let dir = try makeTempDir(); defer { try? FileManager.default.removeItem(at: dir) }
        let capturer = ScreenCapturer(runner: WritingRunner(exitCode: 1, bytes: nil), directory: dir)
        let result = try await CaptureLoader.captureAndLoad(
            .region, capturer: capturer, fallbackScale: 1,
            isCapture: { TempCaptures.isCapture($0, in: dir) })
        #expect(result == nil)
    }
}
