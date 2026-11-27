import Testing
import Foundation
import CoreGraphics
import ImageIO
import UniformTypeIdentifiers
@testable import MarkShotCore

private final class FakeRunner: ProcessRunning, @unchecked Sendable {
    private let lock = NSLock()
    private var _calls: [(URL, [String])] = []
    let exitCode: Int32
    let writesFile: Bool

    init(exitCode: Int32, writesFile: Bool) {
        self.exitCode = exitCode
        self.writesFile = writesFile
    }

    var calls: [(URL, [String])] { lock.lock(); defer { lock.unlock() }; return _calls }

    func run(_ executable: URL, _ arguments: [String]) async throws -> Int32 {
        lock.lock(); _calls.append((executable, arguments)); lock.unlock()
        if writesFile, let path = arguments.last {
            try Exporter.pngData(TestImage.solid(width: 1, height: 1, r: 1, g: 2, b: 3), dpi: 72)
                .write(to: URL(fileURLWithPath: path))
        }
        return exitCode
    }
}

private func makeTempDir() throws -> URL {
    let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    return dir
}

@Suite struct CaptureTests {
    let out = URL(fileURLWithPath: "/tmp/x.png")

    @Test func regionArgs() { #expect(CaptureMode.region.arguments(output: out) == ["-i", "-s", "-x", "/tmp/x.png"]) }
    @Test func windowArgs() { #expect(CaptureMode.window.arguments(output: out) == ["-i", "-w", "-o", "-x", "/tmp/x.png"]) }
    @Test func fullScreenArgs() { #expect(CaptureMode.fullScreen.arguments(output: out) == ["-x", "-m", "/tmp/x.png"]) }

    @Test func usesSystemScreencapture() async throws {
        let dir = try makeTempDir(); defer { try? FileManager.default.removeItem(at: dir) }
        let runner = FakeRunner(exitCode: 0, writesFile: true)
        _ = try await ScreenCapturer(runner: runner, directory: dir).capture(.region)
        #expect(runner.calls.count == 1)
        #expect(runner.calls[0].0.path == "/usr/sbin/screencapture")
    }

    @Test func successReturnsFile() async throws {
        let dir = try makeTempDir(); defer { try? FileManager.default.removeItem(at: dir) }
        let runner = FakeRunner(exitCode: 0, writesFile: true)
        let url = try #require(try await ScreenCapturer(runner: runner, directory: dir).capture(.fullScreen))
        #expect(FileManager.default.fileExists(atPath: url.path))
        #expect(url.pathExtension == "png")
        #expect(url.deletingLastPathComponent().standardizedFileURL == dir.standardizedFileURL)
    }

    @Test func cancelReturnsNil() async throws {
        let dir = try makeTempDir(); defer { try? FileManager.default.removeItem(at: dir) }
        let runner = FakeRunner(exitCode: 1, writesFile: false)
        #expect(try await ScreenCapturer(runner: runner, directory: dir).capture(.region) == nil)
    }

    @Test func failureThrows() async throws {
        let dir = try makeTempDir(); defer { try? FileManager.default.removeItem(at: dir) }
        let runner = FakeRunner(exitCode: 2, writesFile: false)
        await #expect(throws: CaptureError.failed(exitCode: 2)) {
            _ = try await ScreenCapturer(runner: runner, directory: dir).capture(.window)
        }
    }

    @Test func loaderReadsDpi() throws {
        let dir = try makeTempDir(); defer { try? FileManager.default.removeItem(at: dir) }
        let img = TestImage.solid(width: 4, height: 3, r: 9, g: 9, b: 9)
        let f2 = dir.appendingPathComponent("a.png"), f1 = dir.appendingPathComponent("b.png")
        try Exporter.pngData(img, dpi: 144).write(to: f2)
        try Exporter.pngData(img, dpi: 72).write(to: f1)
        let r2 = try ImageLoader.load(f2, fallbackScale: 5)
        #expect(r2.scale == 2)
        #expect(r2.image.width == 4 && r2.image.height == 3)
        #expect(try ImageLoader.load(f1, fallbackScale: 5).scale == 1)
    }

    @Test func loaderFallback() throws {
        let dir = try makeTempDir(); defer { try? FileManager.default.removeItem(at: dir) }
        let file = dir.appendingPathComponent("n.png")
        let data = NSMutableData()
        let dest = CGImageDestinationCreateWithData(data, UTType.png.identifier as CFString, 1, nil)!
        CGImageDestinationAddImage(dest, TestImage.solid(width: 2, height: 2, r: 1, g: 1, b: 1), nil)
        #expect(CGImageDestinationFinalize(dest))
        try (data as Data).write(to: file)
        #expect(try ImageLoader.load(file, fallbackScale: 2).scale == 2)
    }

    @Test func loaderThrowsOnGarbage() throws {
        let dir = try makeTempDir(); defer { try? FileManager.default.removeItem(at: dir) }
        let file = dir.appendingPathComponent("bad.png")
        try Data("nope".utf8).write(to: file)
        #expect(throws: ImageLoadError.unreadable(file)) { try ImageLoader.load(file, fallbackScale: 1) }
    }
}
