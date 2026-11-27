import CoreGraphics
import CoreText
import Foundation

/// Single source of truth for annotation text: the bold system font and multi-line layout.
/// Both `Annotation.textSize` (selection bounds) and the renderer use it so they always agree.
public struct TextLayout {
    let font: CTFont
    let lines: [CTLine]
    let lineHeight: CGFloat
    let ascent: CGFloat
    let size: CGSize

    /// The annotation font (bold system) at `size`. The inline text editor uses it too, so it lines up.
    public static func font(ofSize size: CGFloat) -> CTFont {
        CTFontCreateUIFontForLanguage(.emphasizedSystem, size, nil)
            ?? CTFontCreateWithName("Helvetica-Bold" as CFString, size, nil)
    }

    /// Height of one line: font ascent + descent + leading, so empty lines still occupy a full line.
    public static func lineHeight(of font: CTFont) -> CGFloat {
        CTFontGetAscent(font) + CTFontGetDescent(font) + CTFontGetLeading(font)
    }

    init(_ string: String, fontSize: CGFloat) {
        let font = Self.font(ofSize: fontSize)
        // Without a foreground-colour attribute CTLineDraw fills glyphs black; take the fill from the context
        // so callers' `setFillColor` applies (the stroke pass already uses the context's stroke colour).
        let attrs: [NSAttributedString.Key: Any] = [
            NSAttributedString.Key(kCTFontAttributeName as String): font,
            NSAttributedString.Key(kCTForegroundColorFromContextAttributeName as String): true,
        ]
        let lineHeight = Self.lineHeight(of: font)
        let lines = string.components(separatedBy: "\n").map {
            CTLineCreateWithAttributedString(NSAttributedString(string: $0, attributes: attrs))
        }
        var width = lines.map { CGFloat(CTLineGetTypographicBounds($0, nil, nil, nil)) }.max() ?? 0
        // Empty text gets a one-line, narrow box.
        if string.isEmpty { width = fontSize / 2 }
        self.font = font
        self.lines = lines
        self.lineHeight = lineHeight
        self.ascent = CTFontGetAscent(font)
        self.size = CGSize(width: width, height: lineHeight * CGFloat(lines.count))
    }

    /// Draws with `origin` as the top-left of the text box. `ctx` must be y-down (flipped).
    func draw(at origin: CGPoint, in ctx: CGContext) {
        ctx.saveGState()
        ctx.textMatrix = CGAffineTransform(scaleX: 1, y: -1)
        for (i, line) in lines.enumerated() {
            ctx.textPosition = CGPoint(x: origin.x, y: origin.y + CGFloat(i) * lineHeight + ascent)
            CTLineDraw(line, ctx)
        }
        ctx.restoreGState()
    }
}
