import CoreGraphics

public enum PaletteColor: CaseIterable, Sendable {
    case red, orange, yellow, green, blue, black

    public var cgColor: CGColor {
        let hex: UInt32
        switch self {
        case .red: hex = 0xFF3B30
        case .orange: hex = 0xFF9500
        case .yellow: hex = 0xFFCC00
        case .green: hex = 0x34C759
        case .blue: hex = 0x007AFF
        case .black: hex = 0x1C1C1E
        }
        return CGColor(
            colorSpace: CGColorSpace(name: CGColorSpace.sRGB)!,
            components: [
                CGFloat((hex >> 16) & 0xFF) / 255,
                CGFloat((hex >> 8) & 0xFF) / 255,
                CGFloat(hex & 0xFF) / 255,
                1,
            ])!
    }
}

public enum StrokeWidth: CaseIterable, Sendable {
    case thin, medium, thick

    public var points: CGFloat {
        switch self {
        case .thin: return 2
        case .medium: return 4
        case .thick: return 8
        }
    }
}

public struct AnnotationStyle: Equatable, Sendable {
    public var color: PaletteColor
    public var width: StrokeWidth
    public var fontSize: CGFloat

    public init(color: PaletteColor, width: StrokeWidth, fontSize: CGFloat) {
        self.color = color
        self.width = width
        self.fontSize = fontSize
    }

    public static let `default` = AnnotationStyle(color: .red, width: .medium, fontSize: 18)
}
