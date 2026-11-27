/// The style each tool draws new annotations with: the highlighter keeps its own style,
/// every other tool shares one.
public struct ToolStyles: Equatable, Sendable {
    public var shared: AnnotationStyle = .default
    public var highlight = AnnotationStyle(color: .yellow, width: .medium, fontSize: AnnotationStyle.default.fontSize)

    public init() {}

    public func style(for tool: Tool) -> AnnotationStyle {
        tool == .highlight ? highlight : shared
    }

    public mutating func setColor(_ c: PaletteColor, for tool: Tool) {
        if tool == .highlight { highlight.color = c } else { shared.color = c }
    }

    public mutating func setWidth(_ w: StrokeWidth, for tool: Tool) {
        if tool == .highlight { highlight.width = w } else { shared.width = w }
    }
}
