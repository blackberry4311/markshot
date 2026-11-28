import CoreGraphics
import Testing

@testable import MarkShotCore

@Suite struct ToolStylesTests {
    @Test func highlightDefaultsYellow() {
        let styles = ToolStyles()
        #expect(styles.style(for: .highlight).color == .yellow)
        #expect(styles.style(for: .highlight).width == .medium)
        #expect(styles.style(for: .rect) == .default)
    }

    @Test func otherToolsShareStyle() {
        var styles = ToolStyles()
        styles.setColor(.blue, for: .rect)
        #expect(styles.style(for: .arrow).color == .blue)
        #expect(styles.style(for: .text).color == .blue)
        #expect(styles.style(for: .highlight).color == .yellow)
        styles.setWidth(.thick, for: .select)
        #expect(styles.style(for: .ellipse).width == .thick)
        #expect(styles.style(for: .highlight).width == .medium)
    }

    @Test func highlightColorIsSeparate() {
        var styles = ToolStyles()
        styles.setColor(.green, for: .highlight)
        styles.setWidth(.thin, for: .highlight)
        #expect(styles.style(for: .highlight).color == .green)
        #expect(styles.style(for: .highlight).width == .thin)
        #expect(styles.style(for: .arrow) == .default)
    }

    @Test func toolForKindMapsEveryKind() {
        let r = CGRect(x: 0, y: 0, width: 10, height: 10)
        #expect(Tool(kind: .arrow(start: .zero, end: .zero)) == .arrow)
        #expect(Tool(kind: .line(start: .zero, end: .zero)) == .line)
        #expect(Tool(kind: .rect(r)) == .rect)
        #expect(Tool(kind: .ellipse(r)) == .ellipse)
        #expect(Tool(kind: .highlight(r)) == .highlight)
        #expect(Tool(kind: .pixelate(r)) == .pixelate)
        #expect(Tool(kind: .text(origin: .zero, string: "a")) == .text)
        #expect(Tool(kind: .callout(box: r, tail: .zero, string: "a")) == .callout)
        #expect(Tool(kind: .step(center: .zero, number: 1)) == .step)
    }

    @Test func selectedHighlightPickUpdatesHighlighterOnly() {
        var styles = ToolStyles()
        styles.setColor(.blue, for: Tool(kind: .highlight(CGRect(x: 0, y: 0, width: 10, height: 10))))
        #expect(styles.highlight.color == .blue)
        #expect(styles.shared == .default)
    }

    @Test func customColourIsSharedNotHighlight() {
        var styles = ToolStyles()
        let custom = StyleColor(red: 0.2, green: 0.4, blue: 0.6)
        styles.setColor(custom, for: .arrow)
        #expect(styles.style(for: .pen).color == custom)
        #expect(styles.style(for: .highlight).color == .yellow)
    }

    @Test func presetsKeepTheirValues() {
        let hexes: [PaletteColor: UInt32] = [.red: 0xFF3B30, .orange: 0xFF9500, .yellow: 0xFFCC00,
                                            .green: 0x34C759, .blue: 0x007AFF, .black: 0x1C1C1E]
        for preset in PaletteColor.allCases {
            #expect(preset.hex == hexes[preset])
            #expect(StyleColor(preset) == StyleColor(hex: preset.hex))
            #expect(PaletteColor(preset.styleColor) == preset)
        }
        #expect(StyleColor.red == PaletteColor.red.styleColor)
        #expect(PaletteColor(StyleColor(hex: 0x123456)) == nil)
    }

    @Test func roundingTo8BitFindsThePreset() {
        let nearRed = StyleColor(red: 1 - 1e-9, green: 59.0 / 255 + 1e-7, blue: 48.0 / 255 - 1e-7)
        #expect(PaletteColor(nearRed) == nil)
        #expect(PaletteColor(nearRed.roundedTo8Bit) == .red)
        #expect(StyleColor(hex: 0x7A3EF0).roundedTo8Bit == StyleColor(hex: 0x7A3EF0))
    }

    @Test func styleColorClampsAndIsSRGB() {
        let c = StyleColor(red: 1.2, green: -0.1, blue: 0.5)
        #expect(c.red == 1 && c.green == 0 && c.blue == 0.5)
        #expect(c.cgColor.colorSpace?.name == CGColorSpace.sRGB)
        #expect(c.cgColor.components == [1, 0, 0.5, 1])
        #expect(StyleColor(red: .nan, green: 0, blue: 0).red == 0)
    }

    @Test func textColourFlipsOnlyOnLightFills() {
        let white = StyleColor(red: 1, green: 1, blue: 1)
        for preset in PaletteColor.allCases {
            #expect(preset.styleColor.textColor == (preset == .yellow ? .black : white), "\(preset)")
        }
        #expect(StyleColor(hex: 0xF0F0F0).textColor == .black)
        #expect(StyleColor(hex: 0x303030).textColor == white)
        #expect(abs(white.luminance - 1) < 1e-9 && StyleColor(red: 0, green: 0, blue: 0).luminance == 0)
    }
}
