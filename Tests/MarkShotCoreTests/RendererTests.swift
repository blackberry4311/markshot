import CoreGraphics
import Foundation
import Testing
@testable import MarkShotCore

@Suite struct RendererTests {
    @Test func shadowedKinds() {
        let r = CGRect(x: 0, y: 0, width: 10, height: 10), p = CGPoint.zero
        let kinds: [(AnnotationKind, Bool)] = [
            (.arrow(start: p, end: p), true), (.line(start: p, end: p), true), (.rect(r), true),
            (.ellipse(r), true), (.highlight(r), false), (.pixelate(r), false),
            (.text(origin: p, string: "a"), true), (.callout(box: r, tail: p, string: "a"), true),
            (.step(center: p, number: 1), true), (.stroke(points: [p]), true),
        ]
        for (kind, expected) in kinds { #expect(AnnotationRenderer.isShadowed(kind) == expected) }
    }

    private func white() -> CGImage { TestImage.solid(width: 100, height: 100, r: 255, g: 255, b: 255) }

    private func render(_ doc: MarkupDocument, excluding: Set<UUID> = []) -> CGImage {
        let ctx = AnnotationRenderer.makeContext(size: doc.imageSize)
        AnnotationRenderer.draw(doc, in: ctx, excluding: excluding)
        return ctx.makeImage()!
    }

    private func style(_ c: StyleColor, _ w: StrokeWidth = .thick) -> AnnotationStyle {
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

    @Test func customColourRendersExactly() {
        var doc = MarkupDocument(image: white(), scale: 1)
        let teal = StyleColor(hex: 0x208080)
        doc.add(Annotation(kind: .rect(CGRect(x: 10, y: 10, width: 80, height: 80)), style: style(teal)))
        let edge = TestImage.pixel(render(doc), x: 10, y: 50)
        #expect(abs(Int(edge.r) - 0x20) <= 3 && abs(Int(edge.g) - 0x80) <= 3 && abs(Int(edge.b) - 0x80) <= 3)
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

    @Test func pixelateBlocksAlignToImageOrigin() {
        // Cell-4 checker; cell (1,1) covering pixels 4..<8 is white. With the grid on the image origin the
        // clamped first block of a rect starting at (4,4) is exactly that cell, so it stays pure white.
        let img = TestImage.checker(width: 40, height: 40, cell: 4)
        let px = TestImage.pixels(Pixelator.pixelate(img, rect: CGRect(x: 4, y: 4, width: 20, height: 20), blockSize: 8))
        #expect(px[4][4] == (255, 255, 255, 255) as TestImage.RGBA)
        #expect(px[7][7] == px[4][4])
        // The next block (8..<16) mixes four cells: grey.
        #expect(px[8][8].r > 100 && px[8][8].r < 160)
    }

    @Test func pixelateLeavesOutsideIdenticalToBase() {
        let base = TestImage.checker(width: 100, height: 100, cell: 3)
        var doc = MarkupDocument(image: base, scale: 1)
        let rect = CGRect(x: 21.5, y: 13.2, width: 37, height: 41)
        doc.add(Annotation(kind: .pixelate(rect), style: style(.red)))
        let out = TestImage.pixels(render(doc))
        let ref = TestImage.pixels(base)
        let inside = rect.integral
        var diffOutside = 0, changedInside = 0
        for y in 0..<100 { for x in 0..<100 {
            let same = out[y][x] == ref[y][x]
            if inside.contains(CGPoint(x: x, y: y)) { if !same { changedInside += 1 } } else if !same { diffOutside += 1 }
        } }
        #expect(diffOutside == 0)
        #expect(changedInside > 0)
        // The rendered region matches the public full-image pixelate.
        let expected = TestImage.pixels(Pixelator.pixelate(base, rect: rect, blockSize: Pixelator.blockSize(scale: 1)))
        var mismatch = 0
        for y in 0..<100 { for x in 0..<100 where out[y][x] != expected[y][x] { mismatch += 1 } }
        #expect(mismatch == 0)
    }

    @Test func blockSizeIs14pt() {
        #expect(Pixelator.blockSize(scale: 1) == 14)
        #expect(Pixelator.blockSize(scale: 2) == 28)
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

    @Test func arrowHeadFlankIsPainted() {
        // Thick (8 pt) arrow: the head is 32 long (base at x = 58) and ±18.5 wide at its base.
        var doc = MarkupDocument(image: white(), scale: 1)
        doc.add(Annotation(kind: .arrow(start: CGPoint(x: 10, y: 50), end: CGPoint(x: 90, y: 50)), style: style(.red)))
        let img = render(doc)
        // 12 px off the axis, just past the base: inside the head's flank, well outside the 4 px half-shaft.
        let flank = TestImage.pixel(img, x: 62, y: 62)
        #expect(flank.r > 200 && flank.g < 90 && flank.b < 90)
        // The same distance off the axis at the middle of the shaft: untouched.
        let beside = TestImage.pixel(img, x: 34, y: 62)
        #expect(beside.r > 245 && beside.g > 245 && beside.b > 245)
    }

    // MARK: - Text colour (fill must come from the context, not CoreText's default black)

    @Test func textFillsInItsColour() {
        var doc = MarkupDocument(image: white(), scale: 1)
        doc.add(Annotation(kind: .text(origin: CGPoint(x: 10, y: 20), string: "WM"),
                           style: AnnotationStyle(color: .blue, width: .medium, fontSize: 40)))
        let px = TestImage.pixels(render(doc))
        var blue = 0, dark = 0
        for row in px { for p in row {
            if p.b > 200 && p.r < 60 && p.g < 160 { blue += 1 }
            if p.r < 40 && p.g < 40 && p.b < 40 { dark += 1 }
        } }
        #expect(blue > 20)
        #expect(dark == 0)
    }

    @Test func stepNumberIsWhite() {
        var doc = MarkupDocument(image: TestImage.solid(width: 100, height: 100, r: 0, g: 0, b: 0), scale: 2)
        doc.add(Annotation(kind: .step(center: CGPoint(x: 50, y: 50), number: 8), style: style(.red)))
        let px = TestImage.pixels(render(doc))
        var white = 0
        for y in 40..<60 { for x in 40..<60 where px[y][x].r > 230 && px[y][x].g > 230 && px[y][x].b > 230 {
            white += 1
        } }
        #expect(white > 5)
    }

    @Test func calloutTextIsWhite() {
        var doc = MarkupDocument(image: TestImage.solid(width: 100, height: 100, r: 0, g: 0, b: 0), scale: 1)
        let box = CGRect(x: 5, y: 5, width: 90, height: 60)
        doc.add(Annotation(kind: .callout(box: box, tail: CGPoint(x: 50, y: 95), string: "WWW"), style: style(.blue)))
        let px = TestImage.pixels(render(doc))
        var white = 0
        for y in 10..<60 { for x in 10..<90 where px[y][x].r > 230 && px[y][x].g > 230 && px[y][x].b > 230 {
            white += 1
        } }
        #expect(white > 5)
    }

    @Test func calloutTextIsDarkOnYellow() {
        var doc = MarkupDocument(image: TestImage.solid(width: 100, height: 100, r: 255, g: 255, b: 255), scale: 1)
        let box = CGRect(x: 5, y: 5, width: 90, height: 60)
        doc.add(Annotation(kind: .callout(box: box, tail: CGPoint(x: 50, y: 95), string: "WWW"), style: style(.yellow)))
        let px = TestImage.pixels(render(doc))
        var dark = 0, white = 0
        for y in 10..<60 { for x in 10..<90 {
            if px[y][x].r < 80 && px[y][x].g < 80 && px[y][x].b < 80 { dark += 1 }
            if px[y][x].r > 230 && px[y][x].g > 230 && px[y][x].b > 230 { white += 1 }
        } }
        #expect(dark > 5)
        #expect(white == 0)
    }

    @Test func stepNumberIsDarkOnYellowAndWhiteOnBlue() {
        func counts(_ color: StyleColor) -> (dark: Int, white: Int) {
            var doc = MarkupDocument(image: TestImage.solid(width: 100, height: 100, r: 128, g: 128, b: 128), scale: 1)
            doc.add(Annotation(kind: .step(center: CGPoint(x: 50, y: 50), number: 8), style: style(color)))
            let px = TestImage.pixels(render(doc))
            var dark = 0, white = 0
            for y in 40..<60 { for x in 40..<60 {
                if px[y][x].r < 80 && px[y][x].g < 80 && px[y][x].b < 80 { dark += 1 }
                if px[y][x].r > 230 && px[y][x].g > 230 && px[y][x].b > 230 { white += 1 }
            } }
            return (dark, white)
        }
        let yellow = counts(.yellow), blue = counts(.blue)
        #expect(yellow.dark > 5 && yellow.white == 0)
        #expect(blue.white > 5 && blue.dark == 0)
    }

    // MARK: - Transparency-layer clipping (must not change a single pixel)

    /// Six mixed shapes whose ink and shadow reach past their nominal bounds: a thick diagonal arrow (the head
    /// sticks out past the segment's box), an ellipse, a callout whose tail points outside the box, text with
    /// its halo, a rect and a step. Rendered on a checker so any clipped shadow or edge pixel shows.
    private func mixedDocument(scale: CGFloat) -> MarkupDocument {
        let size = Int(200 * scale)
        var doc = MarkupDocument(image: TestImage.checker(width: size, height: size, cell: 5), scale: scale)
        func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x * scale, y: y * scale) }
        func r(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat) -> CGRect {
            CGRect(x: x * scale, y: y * scale, width: w * scale, height: h * scale)
        }
        doc.add(Annotation(kind: .arrow(start: p(20, 30), end: p(70, 20)), style: style(.red, .thick)))
        doc.add(Annotation(kind: .ellipse(r(110, 15, 60, 35)), style: style(.green, .thick)))
        doc.add(Annotation(kind: .callout(box: r(20, 70, 70, 30), tail: p(100, 125), string: "Wg"),
                           style: style(.blue, .medium)))
        doc.add(Annotation(kind: .text(origin: p(120, 75), string: "Ågj\nWy"),
                           style: AnnotationStyle(color: .orange, width: .thin, fontSize: 24)))
        doc.add(Annotation(kind: .rect(r(30, 140, 50, 40)), style: style(.black, .thick)))
        doc.add(Annotation(kind: .step(center: p(150, 160), number: 7), style: style(.yellow)))
        doc.add(Annotation(kind: .line(start: p(20, 190), end: p(180, 185)), style: style(.red, .medium)))
        doc.add(Annotation(kind: .stroke(points: [p(15, 100), p(40, 125), p(15, 135), p(60, 110), p(55, 95)]),
                           style: style(.blue, .thick)))
        doc.add(Annotation(kind: .stroke(points: [p(185, 120)]), style: style(.green, .thick)))
        doc.add(Annotation(kind: .highlight(r(100, 100, 70, 25)), style: style(.yellow)))
        doc.add(Annotation(kind: .pixelate(r(90, 135, 40, 30)), style: style(.black)))
        return doc
    }

    @Test(arguments: [CGFloat(1), 2])
    func clippedLayersMatchUnclipped(scale: CGFloat) {
        let doc = mixedDocument(scale: scale)
        func draw(clip: Bool) -> [[TestImage.RGBA]] {
            let ctx = AnnotationRenderer.makeContext(size: doc.imageSize)
            AnnotationRenderer.draw(doc, in: ctx, backingScale: 1, clipLayers: clip)
            return TestImage.pixels(ctx.makeImage()!)
        }
        let clipped = draw(clip: true), reference = draw(clip: false)
        var mismatch = 0
        for y in clipped.indices { for x in clipped[y].indices where clipped[y][x] != reference[y][x] { mismatch += 1 } }
        #expect(mismatch == 0)
    }

    // MARK: - Drag snapshot (must not change a single pixel)

    @Test(arguments: [CGFloat(1), 2])
    func snapshotPlusLiveMatchesFullRedraw(scale: CGFloat) throws {
        let doc = mixedDocument(scale: scale)
        func pixels(_ draw: (CGContext) -> Void) -> [[TestImage.RGBA]] {
            let ctx = AnnotationRenderer.makeContext(size: doc.imageSize)
            draw(ctx)
            return TestImage.pixels(ctx.makeImage()!)
        }
        for edited in doc.annotations {
            if case .pixelate = edited.kind { continue }
            let moved = edited.moved(by: CGVector(dx: 7 * scale, dy: -5 * scale))
            var expectedDoc = doc
            expectedDoc.update(moved)
            let expected = pixels { AnnotationRenderer.draw(expectedDoc, in: $0) }
            let plan = try #require(GestureLayers.plan(annotations: doc.annotations, editedID: edited.id,
                                                       previewIsPixelate: false))
            let layered = pixels { ctx in
                AnnotationRenderer.draw(doc, in: ctx, excluding: plan.snapshotExcluding)
                let above = plan.liveAbove.compactMap { doc.annotation(id: $0) }
                AnnotationRenderer.drawAnnotations([moved] + above, scale: doc.scale, in: ctx)
            }
            var mismatch = 0
            for y in expected.indices { for x in expected[y].indices where expected[y][x] != layered[y][x] { mismatch += 1 } }
            #expect(mismatch == 0, "\(edited.kind)")
        }
    }

    @Test func snapshotPlusNewShapeMatchesFullRedraw() throws {
        let doc = mixedDocument(scale: 1)
        let new = Annotation(kind: .stroke(points: [CGPoint(x: 5, y: 5), CGPoint(x: 100, y: 150), CGPoint(x: 190, y: 20)]),
                             style: style(.yellow, .thick))
        var expectedDoc = doc
        expectedDoc.add(new)
        let full = AnnotationRenderer.makeContext(size: doc.imageSize)
        AnnotationRenderer.draw(expectedDoc, in: full)
        let plan = try #require(GestureLayers.plan(annotations: doc.annotations, editedID: nil, previewIsPixelate: false))
        let layered = AnnotationRenderer.makeContext(size: doc.imageSize)
        AnnotationRenderer.draw(doc, in: layered, excluding: plan.snapshotExcluding)
        AnnotationRenderer.drawAnnotations([new], scale: 1, in: layered)
        let expected = TestImage.pixels(full.makeImage()!), got = TestImage.pixels(layered.makeImage()!)
        var mismatch = 0
        for y in expected.indices { for x in expected[y].indices where expected[y][x] != got[y][x] { mismatch += 1 } }
        #expect(mismatch == 0)
    }

    /// The drag snapshot at a Retina scale must match a full render into a bitmap with the same transform:
    /// same shadow size (a bitmap's base space is device pixels) and highlighter multiply over the same
    /// background where the screenshot is transparent.
    @Test func dragSnapshotMatchesFullRenderAt2x() {
        // Left half opaque white, right half transparent (like a window capture's shadow area).
        let ctxImage = AnnotationRenderer.makeContext(size: CGSize(width: 100, height: 100))
        ctxImage.setFillColor(CGColor(gray: 1, alpha: 1))
        ctxImage.fill(CGRect(x: 0, y: 0, width: 50, height: 100))
        var doc = MarkupDocument(image: ctxImage.makeImage()!, scale: 1)
        doc.add(Annotation(kind: .rect(CGRect(x: 20, y: 20, width: 60, height: 40)), style: style(.black, .thick)))
        doc.add(Annotation(kind: .highlight(CGRect(x: 10, y: 70, width: 80, height: 20)), style: style(.yellow)))
        let grey = CGColor(colorSpace: CGColorSpace(name: CGColorSpace.sRGB)!, components: [0.5, 0.5, 0.5, 1])!
        let t = CanvasTransform(zoom: 1, offset: CGPoint(x: 10, y: 10))
        let rect = CGRect(x: 0, y: 0, width: 120, height: 120)
        let snapshot = DragSnapshotRenderer.render(doc, excluding: [], transform: t,
                                                   visibleImageRect: CGRect(x: 0, y: 0, width: 100, height: 100),
                                                   rect: rect, deviceScale: 2,
                                                   colorSpace: CGColorSpace(name: CGColorSpace.sRGB)!, background: grey)!
        let reference = AnnotationRenderer.makeContext(size: CGSize(width: 240, height: 240))
        reference.setFillColor(grey)
        reference.fill(CGRect(x: 0, y: 0, width: 240, height: 240))
        reference.scaleBy(x: 2, y: 2)
        reference.translateBy(x: 10, y: 10)
        reference.clip(to: CGRect(x: 0, y: 0, width: 100, height: 100))
        reference.interpolationQuality = CanvasInterpolation.quality(zoom: 1, backingScale: 2)
        AnnotationRenderer.draw(doc, in: reference, backingScale: 1)
        let a = TestImage.pixels(snapshot), b = TestImage.pixels(reference.makeImage()!)
        var mismatch = 0
        for y in a.indices { for x in a[y].indices {
            let p = a[y][x], q = b[y][x]
            if abs(Int(p.r) - Int(q.r)) > 1 || abs(Int(p.g) - Int(q.g)) > 1 || abs(Int(p.b) - Int(q.b)) > 1 { mismatch += 1 }
        } }
        #expect(mismatch == 0)
        // The shadow below the rect reaches as far as at 1x, doubled (not half of it).
        #expect(a[(64 + 10) * 2 + 3][(50 + 10) * 2].r < 250)
    }

    @Test func gesturePlanRules() {
        let doc = mixedDocument(scale: 1)
        let ids = doc.annotations.map(\.id)
        // Drawing or cropping: everything in the snapshot.
        #expect(GestureLayers.plan(annotations: doc.annotations, editedID: nil, previewIsPixelate: false)
                == GestureLayers.Plan(snapshotExcluding: [], liveAbove: []))
        // Drawing a pixelate region, or editing one: no snapshot.
        #expect(GestureLayers.plan(annotations: doc.annotations, editedID: nil, previewIsPixelate: true) == nil)
        #expect(GestureLayers.plan(annotations: doc.annotations, editedID: ids.last!, previewIsPixelate: false) == nil)
        #expect(GestureLayers.plan(annotations: doc.annotations, editedID: UUID(), previewIsPixelate: false) == nil)
        // Editing the highlight (second to last): the pixelate above it stays in the snapshot.
        let highlight = ids[ids.count - 2]
        #expect(GestureLayers.plan(annotations: doc.annotations, editedID: highlight, previewIsPixelate: false)
                == GestureLayers.Plan(snapshotExcluding: [highlight], liveAbove: []))
        // Editing the first shape: every non-pixelate shape above is live.
        let first = GestureLayers.plan(annotations: doc.annotations, editedID: ids[0], previewIsPixelate: false)
        #expect(first?.liveAbove == Array(ids[1..<(ids.count - 1)]))
    }

    // MARK: - Shadow on a Retina backing

    /// Index of the darkest row in column `x` between `from` and `to` (inclusive).
    private func darkestRow(_ px: [[TestImage.RGBA]], x: Int, from: Int, to: Int) -> Int {
        var best = from
        for y in from...to where px[y][x].r < px[best][x].r { best = y }
        return best
    }

    /// Smoke test only: a 2x render, downsampled, looks like the 1x one. `shadowGeometryFactorsOutBackingScale`
    /// is the real guard for the backing-scale maths.
    @Test func shadowSameAtBackingScale2() {
        var doc = MarkupDocument(image: white(), scale: 1)
        let rect = CGRect(x: 20, y: 20, width: 60, height: 40)
        doc.add(Annotation(kind: .rect(rect), style: style(.black, .thick)))

        let one = AnnotationRenderer.makeContext(size: doc.imageSize)
        AnnotationRenderer.draw(doc, in: one)
        let onePx = TestImage.pixels(one.makeImage()!)

        // A 2x backing: twice the pixels, y-down, scaled by 2, like a Retina window.
        let two = AnnotationRenderer.makeContext(size: CGSize(width: 200, height: 200))
        two.scaleBy(x: 2, y: 2)
        AnnotationRenderer.draw(doc, in: two, backingScale: 2)
        let down = AnnotationRenderer.makeContext(size: doc.imageSize)
        down.interpolationQuality = .high
        down.translateBy(x: 0, y: 100)
        down.scaleBy(x: 1, y: -1)
        down.draw(two.makeImage()!, in: CGRect(x: 0, y: 0, width: 100, height: 100))
        let twoPx = TestImage.pixels(down.makeImage()!)

        // Rows from the stroke's outer edge (y = 64) down hold only shadow.
        let from = Int(rect.maxY) + 4, to = Int(rect.maxY) + 12
        let a = darkestRow(onePx, x: 50, from: from, to: to)
        let b = darkestRow(twoPx, x: 50, from: from, to: to)
        #expect(onePx[a][50].r < 250)  // there is a shadow to compare
        #expect(abs(a - b) <= 1)
    }

    /// The shadow is set in the backing's base space, which already includes the backing scale, so it is
    /// factored out: 1 pt down and 3 pt blur per image point at zoom 1, whatever the backing.
    @Test func shadowGeometryFactorsOutBackingScale() {
        let one = AnnotationRenderer.makeContext(size: CGSize(width: 10, height: 10))
        let g1 = AnnotationRenderer.shadowGeometry(scale: 1, backingScale: 1, in: one)
        let two = AnnotationRenderer.makeContext(size: CGSize(width: 20, height: 20))
        two.scaleBy(x: 2, y: 2)
        let g2 = AnnotationRenderer.shadowGeometry(scale: 1, backingScale: 2, in: two)
        #expect(abs(g1.offset.height) == 1 && abs(g1.blur - 3) < 1e-9)
        #expect(abs(g2.offset.height - g1.offset.height) < 1e-9 && abs(g2.offset.width) < 1e-9)
        #expect(abs(g2.blur - g1.blur) < 1e-9)
    }

    @Test func strokeRendersInk() {
        var doc = MarkupDocument(image: white(), scale: 1)
        doc.add(Annotation(kind: .stroke(points: [CGPoint(x: 10, y: 50), CGPoint(x: 50, y: 50), CGPoint(x: 90, y: 50)]),
                           style: style(.red)))
        let img = render(doc)
        let on = TestImage.pixel(img, x: 50, y: 50)
        #expect(on.r > 200 && on.g < 90)
        let off = TestImage.pixel(img, x: 50, y: 90)
        #expect(off.r == 255 && off.g == 255 && off.b == 255)
    }

    @Test func strokeDotRendersInk() {
        var doc = MarkupDocument(image: white(), scale: 1)
        doc.add(Annotation(kind: .stroke(points: [CGPoint(x: 50, y: 50)]), style: style(.red)))
        let dot = TestImage.pixel(render(doc), x: 50, y: 50)
        #expect(dot.r > 200 && dot.g < 90)
    }

    @Test func strokePathShapes() {
        #expect(StrokePath.path([CGPoint(x: 5, y: 5)]).isEmpty)
        let box = StrokePath.path([CGPoint(x: 10, y: 20), CGPoint(x: 40, y: 60)]).boundingBoxOfPath
        #expect(box == CGRect(x: 10, y: 20, width: 30, height: 40))
    }

    @Test func strokePathSmoothsCorners() {
        let pts = [CGPoint(x: 0, y: 0), CGPoint(x: 100, y: 0), CGPoint(x: 100, y: 100)]
        let path = StrokePath.path(pts)
        // The curve passes through segment midpoints, not the middle vertex.
        let thin = path.copy(strokingWithWidth: 1, lineCap: .butt, lineJoin: .miter, miterLimit: 10)
        #expect(!thin.contains(CGPoint(x: 100, y: 0)))
        #expect(!path.contains(CGPoint(x: 100, y: 0)))
        #expect(thin.contains(CGPoint(x: 50, y: 0)))
        #expect(CGRect(x: 0, y: 0, width: 100, height: 100).contains(path.boundingBoxOfPath))
    }
}
