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

    var calls: [(URL, [String])] { lock.withLock { _calls } }

    func run(_ executable: URL, _ arguments: [String]) async throws -> Int32 {
        lock.withLock { _calls.append((executable, arguments)) }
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

    @Test func regionArgs() { #expect(CaptureMode.region.arguments(output: out) == ["-i", "-s", "/tmp/x.png"]) }
    @Test func windowArgs() { #expect(CaptureMode.window.arguments(output: out) == ["-i", "-w", "-o", "/tmp/x.png"]) }
    @Test func fullScreenArgs() { #expect(CaptureMode.fullScreen.arguments(output: out) == ["-m", "/tmp/x.png"]) }

    @Test func fullScreenOnADisplay() {
        #expect(CaptureMode.fullScreen.arguments(output: out, display: 2) == ["-D", "2", "/tmp/x.png"])
        #expect(CaptureMode.fullScreen.arguments(output: out, display: 0) == ["-m", "/tmp/x.png"])
        #expect(CaptureMode.region.arguments(output: out, display: 2) == ["-i", "-s", "/tmp/x.png"])
    }

    @Test func displayIndexFollowsTheActiveList() {
        #expect(ScreencaptureDisplay.index(of: 7, activeDisplays: [3, 7, 9]) == 2)
        #expect(ScreencaptureDisplay.index(of: 3, activeDisplays: [3, 7, 9]) == 1)
        #expect(ScreencaptureDisplay.index(of: 4, activeDisplays: [3, 7, 9]) == nil)
    }

    @Test func unknownDisplayFallsBackToTheMainOne() async throws {
        let dir = try makeTempDir(); defer { try? FileManager.default.removeItem(at: dir) }
        let runner = FakeRunner(exitCode: 1, writesFile: false)
        _ = try await ScreenCapturer(runner: runner, directory: dir).capture(.fullScreen, display: 5)
        #expect(runner.calls.count == 2)
        #expect(Array(runner.calls[0].1.prefix(2)) == ["-D", "5"])
        #expect(runner.calls[1].1.first == "-m")
    }

    @Test func capturerPassesTheDisplay() async throws {
        let dir = try makeTempDir(); defer { try? FileManager.default.removeItem(at: dir) }
        let runner = FakeRunner(exitCode: 0, writesFile: true)
        _ = try await ScreenCapturer(runner: runner, directory: dir).capture(.fullScreen, display: 2)
        #expect(Array(runner.calls[0].1.prefix(2)) == ["-D", "2"])
    }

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

    @Test func scaleForDPI() {
        #expect(ImageLoader.scale(forDPI: 72) == 1)
        #expect(ImageLoader.scale(forDPI: 96) == 1)
        #expect(ImageLoader.scale(forDPI: 144) == 2)
        #expect(ImageLoader.scale(forDPI: 216) == 3)
        #expect(ImageLoader.scale(forDPI: 600) == 4)
        #expect(ImageLoader.scale(forDPI: 36) == 1)
    }

    private func jpegData(_ image: CGImage, dpi: Double, orientation: Int? = nil) -> Data {
        let data = NSMutableData()
        let dest = CGImageDestinationCreateWithData(data, UTType.jpeg.identifier as CFString, 1, nil)!
        var props: [CFString: Any] = [kCGImagePropertyDPIWidth: dpi, kCGImagePropertyDPIHeight: dpi,
                                      kCGImageDestinationLossyCompressionQuality: 1.0]
        if let orientation { props[kCGImagePropertyOrientation] = orientation }
        CGImageDestinationAddImage(dest, image, props as CFDictionary)
        #expect(CGImageDestinationFinalize(dest))
        return data as Data
    }

    @Test func jpegIgnoresDPI() throws {
        let dir = try makeTempDir(); defer { try? FileManager.default.removeItem(at: dir) }
        let file = dir.appendingPathComponent("a.jpg")
        try jpegData(TestImage.solid(width: 8, height: 8, r: 255, g: 0, b: 0), dpi: 144).write(to: file)
        #expect(try ImageLoader.load(file, fallbackScale: 2).scale == 1)
    }

    @Test func pngDpi96IsOneX() throws {
        let dir = try makeTempDir(); defer { try? FileManager.default.removeItem(at: dir) }
        let file = dir.appendingPathComponent("a.png")
        try Exporter.pngData(TestImage.solid(width: 4, height: 3, r: 1, g: 2, b: 3), dpi: 96).write(to: file)
        #expect(try ImageLoader.load(file, fallbackScale: 5).scale == 1)
    }

    @Test func jpegOrientation6OpensUpright() throws {
        let dir = try makeTempDir(); defer { try? FileManager.default.removeItem(at: dir) }
        let file = dir.appendingPathComponent("o.jpg")
        let ctx = CGContext(data: nil, width: 40, height: 20, bitsPerComponent: 8, bytesPerRow: 0,
                            space: CGColorSpace(name: CGColorSpace.sRGB)!,
                            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        ctx.setFillColor(red: 1, green: 0, blue: 0, alpha: 1)
        ctx.fill(CGRect(x: 0, y: 0, width: 20, height: 20))
        ctx.setFillColor(red: 0, green: 0, blue: 1, alpha: 1)
        ctx.fill(CGRect(x: 20, y: 0, width: 20, height: 20))
        try jpegData(ctx.makeImage()!, dpi: 72, orientation: 6).write(to: file)
        let r = try ImageLoader.load(file, fallbackScale: 2)
        #expect(r.image.width == 20 && r.image.height == 40)
        #expect(r.scale == 1)
        let top = TestImage.pixel(r.image, x: 10, y: 5)
        let bottom = TestImage.pixel(r.image, x: 10, y: 35)
        #expect(top.r > 200 && top.b < 60)
        #expect(bottom.b > 200 && bottom.r < 60)
    }

    @Test func capturePngLoadsFullSizeWithAlpha() throws {
        // A Retina capture: 144 dpi, 300 × 200 px, semi-transparent (as window captures with shadows are).
        let dir = try makeTempDir(); defer { try? FileManager.default.removeItem(at: dir) }
        let file = dir.appendingPathComponent("capture.png")
        let ctx = CGContext(data: nil, width: 300, height: 200, bitsPerComponent: 8, bytesPerRow: 0,
                            space: CGColorSpace(name: CGColorSpace.sRGB)!,
                            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        ctx.setFillColor(red: 0.2, green: 0.4, blue: 0.6, alpha: 0.5)
        ctx.fill(CGRect(x: 0, y: 0, width: 300, height: 200))
        try Exporter.pngData(ctx.makeImage()!, dpi: 144).write(to: file)

        let r = try ImageLoader.load(file, fallbackScale: 1)
        #expect(r.image.width == 300 && r.image.height == 200)
        #expect(r.scale == 2)
        let alphaBearing: [CGImageAlphaInfo] = [.premultipliedLast, .premultipliedFirst, .last, .first]
        #expect(alphaBearing.contains(r.image.alphaInfo))
        let a = TestImage.pixel(r.image, x: 150, y: 100).a
        #expect(a > 120 && a < 136)
    }
}
