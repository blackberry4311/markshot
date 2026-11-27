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
}
