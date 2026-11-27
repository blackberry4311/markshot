public enum Tool: CaseIterable, Sendable {
    case select, arrow, line, pen, rect, ellipse, text, callout, step, highlight, pixelate, crop

    public var shortcut: Character {
        switch self {
        case .select: return "v"
        case .arrow: return "a"
        case .line: return "l"
        case .pen: return "p"
        case .rect: return "r"
        case .ellipse: return "o"
        case .text: return "t"
        case .callout: return "c"
        case .step: return "n"
        case .highlight: return "h"
        case .pixelate: return "b"
        case .crop: return "k"
        }
    }

    /// The tool whose single-letter shortcut is `key` (case-insensitive).
    public init?(shortcut key: Character) {
        guard let tool = Tool.allCases.first(where: { $0.shortcut == Character(key.lowercased()) }) else { return nil }
        self = tool
    }

    /// Whether switching from `old` to `new` drops the selection. Moving to a different tool other than Select
    /// clears it, so a colour or width pick goes to the new tool instead of restyling the old selection.
    /// Switching to Select (or re-choosing the same tool) keeps it.
    public static func shouldClearSelection(from old: Tool, to new: Tool) -> Bool {
        new != old && new != .select
    }

    /// The tool whose style a colour or width pick updates: the selected annotation's tool, else `current`.
    public static func styleTarget(selectedKind: AnnotationKind?, current: Tool) -> Tool {
        selectedKind.map(Tool.init(kind:)) ?? current
    }

    /// The drawing tool that makes annotations of `kind`.
    public init(kind: AnnotationKind) {
        switch kind {
        case .arrow: self = .arrow
        case .line: self = .line
        case .rect: self = .rect
        case .ellipse: self = .ellipse
        case .highlight: self = .highlight
        case .pixelate: self = .pixelate
        case .text: self = .text
        case .callout: self = .callout
        case .step: self = .step
        case .stroke: self = .pen
        }
    }

    public var symbolName: String {
        switch self {
        case .select: return "cursorarrow"
        case .arrow: return "arrow.up.right"
        case .line: return "line.diagonal"
        case .pen: return "pencil.tip"
        case .rect: return "rectangle"
        case .ellipse: return "circle"
        case .text: return "textformat"
        case .callout: return "text.bubble"
        case .step: return "1.circle"
        case .highlight: return "highlighter"
        case .pixelate: return "mosaic"
        case .crop: return "crop"
        }
    }
}
