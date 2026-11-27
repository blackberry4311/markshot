import CoreGraphics
import Foundation
import Testing
@testable import MarkShotCore

@Suite struct RendererTests {
    private func white() -> CGImage { TestImage.solid(width: 100, height: 100, r: 255, g: 255, b: 255) }

    private func render(_ doc: MarkupDocument, excluding: Set<UUID> = []) -> CGImage {
        let ctx = AnnotationRenderer.makeContext(size: doc.imageSize)
        AnnotationRenderer.draw(doc, in: ctx, excluding: excluding)
        return ctx.makeImage()!
    }

    private func style(_ c: PaletteColor, _ w: StrokeWidth = .thick) -> AnnotationStyle {
        AnnotationStyle(color: c, width: w, fontSize: 18)
    }

    @Test func rectStrokeIsRed() {
        var doc = MarkupDocument(image: white(), scale: 1)
        doc.add(Annotation(kind: .rect(CGRect(x: 10, y: 10, width: 80, height: 80)), style: style(.red)))
        let img = render(doc)
        let edge = TestImage.pixel(img, x: 10, y: 50)
        #expect(edge.r > 200 && edge.g < 90)
        let mid = TestImage.pixel(img, x: 50, y: 50)
        #expect(mid.r == 255 && mid.g == 255 && mid.b == 255)
    }

    @Test func yAxisPointsDown() {
        var doc = MarkupDocument(image: white(), scale: 1)
        doc.add(Annotation(kind: .highlight(CGRect(x: 0, y: 0, width: 100, height: 10)), style: style(.black)))
        let img = render(doc)
        let top = TestImage.pixel(img, x: 50, y: 5)
        #expect(top.r < 200 && top.g < 200 && top.b < 200)
        let bottom = TestImage.pixel(img, x: 50, y: 95)
        #expect(bottom.r == 255 && bottom.g == 255 && bottom.b == 255)
    }

    @Test func baseImageOrientationPreserved() {
        // Top half black, bottom half white.
        let ctx = AnnotationRenderer.makeContext(size: CGSize(width: 100, height: 100))
        ctx.setFillColor(CGColor(gray: 0, alpha: 1))
        ctx.fill(CGRect(x: 0, y: 0, width: 100, height: 50))
        ctx.setFillColor(CGColor(gray: 1, alpha: 1))
        ctx.fill(CGRect(x: 0, y: 50, width: 100, height: 50))
        let base = ctx.makeImage()!
        #expect(TestImage.pixel(base, x: 50, y: 10).r < 10)
        let img = render(MarkupDocument(image: base, scale: 1))
        #expect(TestImage.pixel(img, x: 50, y: 10).r < 10)
        #expect(TestImage.pixel(img, x: 50, y: 90).r > 245)
    }

    @Test func highlightMultiplies() {
        let black = TestImage.solid(width: 100, height: 100, r: 0, g: 0, b: 0)
        var doc = MarkupDocument(image: black, scale: 1)
        doc.add(Annotation(kind: .highlight(CGRect(x: 0, y: 0, width: 100, height: 100)), style: style(.yellow)))
        let p = TestImage.pixel(render(doc), x: 50, y: 50)
        #expect(p.r < 40 && p.g < 40 && p.b < 40)
    }

    @Test func pixelateUniformBlocks() {
        let img = TestImage.checker(width: 100, height: 100, cell: 1)
        let out = Pixelator.pixelate(img, rect: CGRect(x: 0, y: 0, width: 16, height: 16), blockSize: 8)
        let px = TestImage.pixels(out)
        let first = px[0][0]
        for y in 0..<8 { for x in 0..<8 { #expect(px[y][x] == first) } }
        // Outside the rect the checker is untouched.
        #expect(px[0][20].r != px[0][21].r)
    }

    @Test func pixelateClampsOutOfBounds() {
        let out = Pixelator.pixelate(white(), rect: CGRect(x: 90, y: 90, width: 50, height: 50), blockSize: 8)
        #expect(out.width == 100 && out.height == 100)
    }

    @Test func blockSizeRule() {
        #expect(Pixelator.blockSize(scale: 1) == 8)
        #expect(Pixelator.blockSize(scale: 2) == 16)
        #expect(Pixelator.blockSize(scale: 0.25) == 4)
    }

    @Test func excludedNotDrawn() {
        var doc = MarkupDocument(image: white(), scale: 1)
        let a = Annotation(kind: .rect(CGRect(x: 10, y: 10, width: 80, height: 80)), style: style(.red))
        doc.add(a)
        let p = TestImage.pixel(render(doc, excluding: [a.id]), x: 10, y: 50)
        #expect(p.r == 255 && p.g == 255 && p.b == 255)
    }

    @Test func textDrawsInsideItsMeasuredBounds() {
        var doc = MarkupDocument(image: white(), scale: 1)
        let a = Annotation(kind: .text(origin: CGPoint(x: 20, y: 30), string: "Hi\nthere"), style: style(.black))
        doc.add(a)
        let b = a.bounds(scale: 1)
        let px = TestImage.pixels(render(doc))
        var inside = false, outside = false
        for y in 0..<100 { for x in 0..<100 where px[y][x].r < 128 {
            if b.insetBy(dx: -3, dy: -3).contains(CGPoint(x: x, y: y)) { inside = true } else { outside = true }
        } }
        #expect(inside && !outside)
    }

    @Test func arrowHeadAtEndShaftStopsAtBase() {
        var doc = MarkupDocument(image: white(), scale: 1)
        doc.add(Annotation(kind: .arrow(start: CGPoint(x: 10, y: 50), end: CGPoint(x: 90, y: 50)), style: style(.red, .medium)))
        let img = render(doc)
        let tip = TestImage.pixel(img, x: 85, y: 50)
        #expect(tip.r > 200 && tip.g < 90)
        let beyond = TestImage.pixel(img, x: 97, y: 50)
        #expect(beyond.g > 200)
    }
}
