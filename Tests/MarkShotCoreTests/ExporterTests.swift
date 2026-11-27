import AppKit
import ImageIO
import Testing
@testable import MarkShotCore

@Suite struct ExporterTests {
    private func doc(scale: CGFloat, crop: CGRect? = nil) -> MarkupDocument {
        var d = MarkupDocument(image: TestImage.solid(width: 200, height: 100, r: 10, g: 20, b: 30), scale: scale)
        d.cropRect = crop
        return d
    }

    private func dpiWidth(_ data: Data) -> Double? {
        let src = CGImageSourceCreateWithData(data as CFData, nil)!
        let props = CGImageSourceCopyPropertiesAtIndex(src, 0, nil) as? [CFString: Any]
        return props?[kCGImagePropertyDPIWidth] as? Double
    }

    @Test func fullKeepsPixels() {
        let d = doc(scale: 2)
        let full = Exporter.flatten(d, scale: .full)
        let one = Exporter.flatten(d, scale: .oneX)
        #expect((full.width, full.height) == (200, 100))
        #expect((one.width, one.height) == (100, 50))
    }

    @Test func cropApplied() {
        let d = doc(scale: 2, crop: CGRect(x: 20, y: 10, width: 100, height: 50))
        let full = Exporter.flatten(d, scale: .full)
        let one = Exporter.flatten(d, scale: .oneX)
        #expect((full.width, full.height) == (100, 50))
        #expect((one.width, one.height) == (50, 25))
    }

    @Test func oneXEqualsFullAtScaleOne() {
        let d = doc(scale: 1)
        let full = Exporter.flatten(d, scale: .full)
        let one = Exporter.flatten(d, scale: .oneX)
        #expect((full.width, full.height) == (200, 100))
        #expect((one.width, one.height) == (200, 100))
    }

    @Test func oneXKeepsOrientation() {
        let d = MarkupDocument(image: TestImage.checker(width: 200, height: 200, cell: 100), scale: 2)
        let one = Exporter.flatten(d, scale: .oneX)
        #expect(TestImage.pixel(one, x: 10, y: 10).r > 240)   // top-left white
        #expect(TestImage.pixel(one, x: 70, y: 10).r < 15)    // top-right black
        #expect(TestImage.pixel(one, x: 10, y: 70).r < 15)    // bottom-left black
    }

    @Test func pngDpiRoundTrips() {
        let img = Exporter.flatten(doc(scale: 2), scale: .full)
        #expect(dpiWidth(Exporter.pngData(img, dpi: 144)) == 144)
    }

    @Test func copyWritesPngThenTiff() throws {
        let pb = NSPasteboard(name: .init("test-\(UUID())"))
        defer { pb.releaseGlobally() }
        #expect(Exporter.copy(doc(scale: 2), scale: .oneX, to: pb))  // reports success, so the editor records the export
        let types = pb.types ?? []
        #expect(types.first == .png)
        #expect(types.contains(.tiff))
        let png = try #require(pb.data(forType: .png))
        let src = try #require(CGImageSourceCreateWithData(png as CFData, nil))
        let img = try #require(CGImageSourceCreateImageAtIndex(src, 0, nil))
        #expect((img.width, img.height) == (100, 50))
    }

    @Test func saveWritesFile() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("exp-\(UUID())")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let url = dir.appendingPathComponent("a.png")
        try Exporter.save(doc(scale: 2), to: url)
        let data = try Data(contentsOf: url)
        #expect(dpiWidth(data) == 144)
    }

    @Test func defaultFileNameFormat() {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "UTC")!
        let date = cal.date(from: DateComponents(year: 2026, month: 11, day: 27, hour: 14, minute: 5, second: 9))!
        #expect(Exporter.defaultFileName(for: date, timeZone: TimeZone(identifier: "UTC")!)
                == "Screenshot 2026-11-27 at 14.05.09.png")
    }

    private func square(crop: CGRect?) -> MarkupDocument {
        var d = MarkupDocument(image: TestImage.solid(width: 100, height: 100, r: 10, g: 20, b: 30), scale: 1)
        d.cropRect = crop
        return d
    }

    @Test func exporterClampsCrop() {
        // Out of bounds: clipped to the image.
        let out = square(crop: CGRect(x: -20, y: -20, width: 60, height: 60))
        #expect(Exporter.effectiveCrop(out) == CGRect(x: 0, y: 0, width: 40, height: 40))
        let outImage = Exporter.flatten(out, scale: .full)
        #expect((outImage.width, outImage.height) == (40, 40))

        // Fractional: grown to whole pixels, never cut inside the original.
        let original = CGRect(x: 10.4, y: 10.6, width: 20.2, height: 20.2)
        let frac = Exporter.effectiveCrop(square(crop: original))
        #expect(frac == frac.integral)
        #expect(frac.contains(original))
        let fracImage = Exporter.flatten(square(crop: original), scale: .full)
        #expect((CGFloat(fracImage.width), CGFloat(fracImage.height)) == (frac.width, frac.height))

        // Degenerate (zero width): the whole image.
        let flat = square(crop: CGRect(x: 30, y: 30, width: 0, height: 50))
        #expect(Exporter.effectiveCrop(flat) == CGRect(x: 0, y: 0, width: 100, height: 100))
        let flatImage = Exporter.flatten(flat, scale: .full)
        #expect((flatImage.width, flatImage.height) == (100, 100))
    }
}
