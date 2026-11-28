import CoreGraphics

/// An opaque colour in sRGB, each component 0…1. Annotations store this, so any colour works; the six
/// toolbar presets are `PaletteColor`s (and the static members below).
public struct StyleColor: Hashable, Sendable {
    public let red: CGFloat
    public let green: CGFloat
    public let blue: CGFloat

    /// Components outside 0…1 (e.g. from an extended-range colour) are clamped.
    public init(red: CGFloat, green: CGFloat, blue: CGFloat) {
        self.red = Self.clamp(red)
        self.green = Self.clamp(green)
        self.blue = Self.clamp(blue)
    }

    /// `0xRRGGBB`.
    public init(hex: UInt32) {
        self.init(red: CGFloat((hex >> 16) & 0xFF) / 255,
                  green: CGFloat((hex >> 8) & 0xFF) / 255,
                  blue: CGFloat(hex & 0xFF) / 255)
    }

    public init(_ preset: PaletteColor) { self = preset.styleColor }

    /// The nearest colour with 8-bit components (what a hex value can name). Colours from a colour picker go
    /// through this, so typing a preset's hex gives exactly that preset.
    public var roundedTo8Bit: StyleColor {
        StyleColor(red: (red * 255).rounded() / 255, green: (green * 255).rounded() / 255,
                   blue: (blue * 255).rounded() / 255)
    }

    public var cgColor: CGColor {
        CGColor(colorSpace: CGColorSpace(name: CGColorSpace.sRGB)!, components: [red, green, blue, 1])!
    }

    public static let red = PaletteColor.red.styleColor
    public static let orange = PaletteColor.orange.styleColor
    public static let yellow = PaletteColor.yellow.styleColor
    public static let green = PaletteColor.green.styleColor
    public static let blue = PaletteColor.blue.styleColor
    public static let black = PaletteColor.black.styleColor

    /// WCAG relative luminance, 0 (black) … 1 (white).
    public var luminance: CGFloat {
        func linear(_ c: CGFloat) -> CGFloat { c <= 0.04045 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4) }
        return 0.2126 * linear(red) + 0.7152 * linear(green) + 0.0722 * linear(blue)
    }

    /// Fills lighter than this get dark text (of the presets, only yellow).
    public static let lightFillThreshold: CGFloat = 0.5

    /// The colour of text drawn on this fill (callout text, step numbers): white, or the black preset on a
    /// light fill so it stays readable.
    public var textColor: StyleColor {
        luminance > Self.lightFillThreshold ? .black : StyleColor(red: 1, green: 1, blue: 1)
    }

    private static func clamp(_ v: CGFloat) -> CGFloat { v.isNaN ? 0 : min(max(v, 0), 1) }
}

/// The six one-click colours in the editor toolbar.
public enum PaletteColor: CaseIterable, Sendable {
    case red, orange, yellow, green, blue, black

    public var hex: UInt32 {
        switch self {
        case .red: return 0xFF3B30
        case .orange: return 0xFF9500
        case .yellow: return 0xFFCC00
        case .green: return 0x34C759
        case .blue: return 0x007AFF
        case .black: return 0x1C1C1E
        }
    }

    public var styleColor: StyleColor { StyleColor(hex: hex) }

    public var cgColor: CGColor { styleColor.cgColor }

    /// The preset with exactly this colour, if any.
    public init?(_ color: StyleColor) {
        guard let match = Self.allCases.first(where: { $0.styleColor == color }) else { return nil }
        self = match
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
    public var color: StyleColor
    public var width: StrokeWidth
    public var fontSize: CGFloat

    public init(color: StyleColor, width: StrokeWidth, fontSize: CGFloat) {
        self.color = color
        self.width = width
        self.fontSize = fontSize
    }

    public static let `default` = AnnotationStyle(color: .red, width: .medium, fontSize: 18)
}
