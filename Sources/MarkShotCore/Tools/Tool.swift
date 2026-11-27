public enum Tool: CaseIterable, Sendable {
    case select, arrow, line, rect, ellipse, text, callout, step, highlight, pixelate, crop

    public var shortcut: Character {
        switch self {
        case .select: return "v"
        case .arrow: return "a"
        case .line: return "l"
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

    public var symbolName: String {
        switch self {
        case .select: return "cursorarrow"
        case .arrow: return "arrow.up.right"
        case .line: return "line.diagonal"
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
