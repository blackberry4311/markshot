// Generates Resources/AppIcon.icns. Run from the repo root: `swift scripts/make-icon.swift`
// The icon: a macOS-style rounded square in deep blue, white viewfinder corners,
// a red annotation arrow and a numbered step marker — "screenshot + markup".
import AppKit
import CoreGraphics
import Foundation

func drawIcon(size: CGFloat) -> CGImage {
    let px = Int(size)
    let cs = CGColorSpace(name: CGColorSpace.sRGB)!
    let ctx = CGContext(data: nil, width: px, height: px, bitsPerComponent: 8, bytesPerRow: 0,
                        space: cs, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    let s = size / 1024  // design in a 1024 grid
    ctx.scaleBy(x: s, y: s)
    // y-down to match the design coordinates below
    ctx.translateBy(x: 0, y: 1024)
    ctx.scaleBy(x: 1, y: -1)

    func color(_ hex: UInt32, _ a: CGFloat = 1) -> CGColor {
        CGColor(red: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255,
                blue: CGFloat(hex & 0xFF) / 255, alpha: a)
    }

    // Body: Apple's icon grid — 824 square, 100 inset, ~185 corner radius, soft shadow.
    let body = CGRect(x: 100, y: 100, width: 824, height: 824)
    let bodyPath = CGPath(roundedRect: body, cornerWidth: 185, cornerHeight: 185, transform: nil)
    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -12), blur: 28, color: color(0x000000, 0.35))
    ctx.addPath(bodyPath); ctx.setFillColor(color(0x1E3A8A)); ctx.fillPath()
    ctx.restoreGState()

    ctx.saveGState()
    ctx.addPath(bodyPath); ctx.clip()
    let gradient = CGGradient(colorsSpace: cs, colors: [color(0x3B82F6), color(0x1E3A8A)] as CFArray,
                              locations: [0, 1])!
    ctx.drawLinearGradient(gradient, start: CGPoint(x: 512, y: 100), end: CGPoint(x: 512, y: 924), options: [])
    // Subtle top sheen
    ctx.setFillColor(color(0xFFFFFF, 0.08))
    ctx.fillEllipse(in: CGRect(x: -100, y: -520, width: 1224, height: 900))
    ctx.restoreGState()

    // Viewfinder corners
    ctx.setStrokeColor(color(0xFFFFFF)); ctx.setLineWidth(46); ctx.setLineCap(.round); ctx.setLineJoin(.round)
    let inset: CGFloat = 230, len: CGFloat = 150
    let lo = inset, hi = 1024 - inset
    for (cx, cy, dx, dy) in [(lo, lo, 1.0, 1.0), (hi, lo, -1.0, 1.0), (lo, hi, 1.0, -1.0), (hi, hi, -1.0, -1.0)] {
        ctx.move(to: CGPoint(x: cx, y: cy + dy * len))
        ctx.addLine(to: CGPoint(x: cx, y: cy))
        ctx.addLine(to: CGPoint(x: cx + dx * len, y: cy))
        ctx.strokePath()
    }

    // Red annotation arrow pointing toward the centre, with a white outline so it reads on blue.
    let tail = CGPoint(x: 330, y: 700), tip = CGPoint(x: 590, y: 440)
    let angle = atan2(tip.y - tail.y, tip.x - tail.x)
    let headLen: CGFloat = 130, half: CGFloat = .pi / 6
    let base = CGPoint(x: tip.x - cos(angle) * headLen * 0.8, y: tip.y - sin(angle) * headLen * 0.8)
    let left = CGPoint(x: tip.x - cos(angle - half) * headLen, y: tip.y - sin(angle - half) * headLen)
    let right = CGPoint(x: tip.x - cos(angle + half) * headLen, y: tip.y - sin(angle + half) * headLen)
    func arrow(stroke: CGFloat, color c: CGColor) {
        ctx.setStrokeColor(c); ctx.setFillColor(c); ctx.setLineWidth(stroke)
        ctx.move(to: tail); ctx.addLine(to: base); ctx.strokePath()
        ctx.move(to: tip); ctx.addLine(to: left); ctx.addLine(to: right); ctx.closePath()
        ctx.setLineWidth(stroke * 0.6); ctx.drawPath(using: .fillStroke)
    }
    arrow(stroke: 72, color: color(0xFFFFFF))
    arrow(stroke: 44, color: color(0xFF3B30))

    // Numbered step marker, top-right of the arrow tip
    let stepCenter = CGPoint(x: 640, y: 610), r: CGFloat = 88
    ctx.setFillColor(color(0xFFFFFF))
    ctx.fillEllipse(in: CGRect(x: stepCenter.x - r - 14, y: stepCenter.y - r - 14, width: (r + 14) * 2, height: (r + 14) * 2))
    ctx.setFillColor(color(0xFF3B30))
    ctx.fillEllipse(in: CGRect(x: stepCenter.x - r, y: stepCenter.y - r, width: r * 2, height: r * 2))
    let font = NSFont.systemFont(ofSize: 128, weight: .heavy)
    let text = NSAttributedString(string: "1", attributes: [.font: font, .foregroundColor: NSColor.white])
    let line = CTLineCreateWithAttributedString(text)
    let bounds = CTLineGetBoundsWithOptions(line, .useGlyphPathBounds)
    ctx.saveGState()
    // CoreText draws y-up: flip locally around the text baseline.
    ctx.translateBy(x: stepCenter.x - bounds.midX, y: stepCenter.y + bounds.midY)
    ctx.scaleBy(x: 1, y: -1)
    ctx.textPosition = .zero
    CTLineDraw(line, ctx)
    ctx.restoreGState()

    return ctx.makeImage()!
}

func writePNG(_ image: CGImage, to url: URL) {
    let dest = CGImageDestinationCreateWithURL(url as CFURL, "public.png" as CFString, 1, nil)!
    CGImageDestinationAddImage(dest, image, nil)
    precondition(CGImageDestinationFinalize(dest), "failed to write \(url.path)")
}

let fm = FileManager.default
let iconset = URL(fileURLWithPath: "build/AppIcon.iconset")
try? fm.removeItem(at: iconset)
try fm.createDirectory(at: iconset, withIntermediateDirectories: true)
for base in [16, 32, 128, 256, 512] {
    writePNG(drawIcon(size: CGFloat(base)), to: iconset.appendingPathComponent("icon_\(base)x\(base).png"))
    writePNG(drawIcon(size: CGFloat(base * 2)), to: iconset.appendingPathComponent("icon_\(base)x\(base)@2x.png"))
}
writePNG(drawIcon(size: 1024), to: URL(fileURLWithPath: "build/AppIcon-preview.png"))

let task = Process()
task.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil")
task.arguments = ["-c", "icns", iconset.path, "-o", "Resources/AppIcon.icns"]
try task.run(); task.waitUntilExit()
precondition(task.terminationStatus == 0, "iconutil failed")
print("Wrote Resources/AppIcon.icns (preview: build/AppIcon-preview.png)")
