import MarkShotCore

extension Tool {
    /// Display name for tooltips and undo action names.
    var title: String {
        switch self {
        case .select: return "Select"
        case .arrow: return "Arrow"
        case .line: return "Line"
        case .rect: return "Rectangle"
        case .ellipse: return "Ellipse"
        case .text: return "Text"
        case .callout: return "Callout"
        case .step: return "Step"
        case .pen: return "Pen"
        case .highlight: return "Highlight"
        case .pixelate: return "Pixelate"
        case .crop: return "Crop"
        }
    }
}
