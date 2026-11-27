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
}
