import SwiftUI
import MarkShotCore

/// Tools, palette, stroke widths, then Copy / Save / Share, and Delete for captures. Hosted in an `NSHostingView` above the canvas.
@MainActor
struct EditorToolbar: View {
    let state: EditorState
    /// Set by the editor window once it exists; the buttons show disabled until then.
    var onCopy: ((ExportScale) -> Void)?
    var onSave: (() -> Void)?
    /// Gets the Share button's view and its bounds, to anchor the share picker.
    var onShare: ((NSView, NSRect) -> Void)?
    /// The custom swatch: applies the last custom colour and opens the macOS colour panel next to the swatch,
    /// whose view it gets.
    var onCustomColor: ((NSView) -> Void)?
    /// Delete Screenshot; nil hides the button (editors of opened images, whose file is the user's).
    var onDelete: (() -> Void)?
    /// Runs after every toolbar action; the editor window uses it to hand keyboard focus back to the
    /// canvas (or an open text edit), so the editor's shortcuts keep working after a toolbar click.
    var onAction: (() -> Void)?

    var body: some View {
        HStack(spacing: 10) {
            HStack(spacing: 2) {
                ForEach(Tool.allCases, id: \.self) { tool in
                    ToolButton(tool: tool, isSelected: state.tool == tool) { perform { state.tool = tool } }
                }
            }
            Divider().frame(height: 20)
            HStack(spacing: 4) {
                ForEach(PaletteColor.allCases, id: \.self) { color in
                    SwatchButton(color: color, isSelected: state.displayedStyle.color == color.styleColor) {
                        perform { state.setColor(color.styleColor) }
                    }
                }
                CustomSwatchButton(color: CustomColor.shared.last,
                                   isSelected: PaletteColor(state.displayedStyle.color) == nil) { view in
                    perform { onCustomColor?(view) }
                }
                .disabled(onCustomColor == nil)
            }
            Divider().frame(height: 20)
            HStack(spacing: 2) {
                ForEach(StrokeWidth.allCases, id: \.self) { width in
                    WidthButton(width: width, isSelected: state.displayedStyle.width == width) { perform { state.setWidth(width) } }
                }
            }
            Spacer(minLength: 10)
            Menu {
                Button("Copy 1×") { perform { onCopy?(.oneX) } }
            } label: {
                Label("Copy", systemImage: "doc.on.doc")
            } primaryAction: {
                perform { onCopy?(.full) }
            }
            .labelStyle(.iconOnly)
            .fixedSize()
            .disabled(onCopy == nil)
            .help("Copy to clipboard (⌘C); the menu has Copy 1× (⌥⌘C)")
            Button { perform { onSave?() } } label: { Label("Save", systemImage: "square.and.arrow.down") }
                .labelStyle(.iconOnly)
                .disabled(onSave == nil)
                .help("Save as PNG (⌘S)")
            ShareButton(isEnabled: onShare != nil) { view in perform { onShare?(view, view.bounds) } }
            if let onDelete {
                // Not through `perform`: the window is closed by then, so there is no focus to hand back.
                Button { onDelete() } label: { Label("Delete Screenshot", systemImage: "trash") }
                    .labelStyle(.iconOnly)
                    .help("Delete screenshot (⌘⌫)")
            }
        }
        .focusable(false)
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .frame(maxWidth: .infinity)
        .background(.bar)
        .overlay(alignment: .bottom) { Divider() }
    }

    /// Every toolbar action goes through here, so it ends with `onAction`.
    private func perform(_ action: () -> Void) {
        action()
        onAction?()
    }
}

/// The Share button. An empty `NSView` sits behind it (via `.background`) and is handed to `action`, so the
/// share picker can anchor to the button's real frame.
private struct ShareButton: View {
    let isEnabled: Bool
    let action: (NSView) -> Void
    @State private var anchor = AnchorBox()

    var body: some View {
        Button { if let view = anchor.view { action(view) } } label: {
            Label("Share", systemImage: "square.and.arrow.up")
        }
        .labelStyle(.iconOnly)
        .background(AnchorView(box: anchor))
        .disabled(!isEnabled)
        .help("Share (AirDrop, Messages, Mail…)")
    }
}

@MainActor
private final class AnchorBox {
    weak var view: NSView?
}

private struct AnchorView: NSViewRepresentable {
    let box: AnchorBox

    func makeNSView(context: Context) -> NSView {
        let view = NSView()
        box.view = view
        return view
    }

    func updateNSView(_ nsView: NSView, context: Context) { box.view = nsView }
}

private struct ToolButton: View {
    let tool: Tool
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: tool.symbolName)
                .frame(width: 26, height: 24)
                .contentShape(Rectangle())
        }
        .buttonStyle(ToolbarItemStyle(isSelected: isSelected))
        .help("\(tool.title) (\(tool.shortcut.uppercased()))")
    }
}

private struct SwatchButton: View {
    let color: PaletteColor
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Circle()
                .fill(Color(cgColor: color.cgColor))
                .frame(width: 16, height: 16)
                .padding(3)
                .overlay(Circle().strokeBorder(isSelected ? Color.accentColor : .clear, lineWidth: 2))
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .help(color.title)
    }
}

/// A rainbow ring, filled with the last custom colour once there is one.
private struct CustomSwatchButton: View {
    let color: StyleColor?
    let isSelected: Bool
    /// Gets the swatch's view, so the colour panel can open next to it.
    let action: (NSView) -> Void
    @State private var anchor = AnchorBox()

    var body: some View {
        Button { if let view = anchor.view { action(view) } } label: {
            ZStack {
                Circle().strokeBorder(AngularGradient(colors: [.red, .yellow, .green, .cyan, .blue, .purple, .red],
                                                      center: .center), lineWidth: 3)
                if let color { Circle().fill(Color(cgColor: color.cgColor)).padding(4) }
            }
            .frame(width: 16, height: 16)
            .padding(3)
            .overlay(Circle().strokeBorder(isSelected ? Color.accentColor : .clear, lineWidth: 2))
            .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .background(AnchorView(box: anchor))
        .help("Custom Colour…")
        .accessibilityLabel("Custom Colour")
    }
}

private struct WidthButton: View {
    let width: StrokeWidth
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Capsule()
                .frame(width: 16, height: width.points * 0.75)
                .frame(width: 26, height: 24)
                .contentShape(Rectangle())
        }
        .buttonStyle(ToolbarItemStyle(isSelected: isSelected))
        .help(width.title)
    }
}

/// Borderless square button with an accent background when selected.
private struct ToolbarItemStyle: ButtonStyle {
    let isSelected: Bool

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .foregroundStyle(isSelected ? Color.white : Color.primary)
            .background(RoundedRectangle(cornerRadius: 5).fill(background(pressed: configuration.isPressed)))
    }

    private func background(pressed: Bool) -> Color {
        if isSelected { return .accentColor }
        return pressed ? Color.primary.opacity(0.15) : .clear
    }
}

private extension PaletteColor {
    var title: String {
        switch self {
        case .red: return "Red"
        case .orange: return "Orange"
        case .yellow: return "Yellow"
        case .green: return "Green"
        case .blue: return "Blue"
        case .black: return "Black"
        }
    }
}

private extension StrokeWidth {
    var title: String {
        switch self {
        case .thin: return "Thin"
        case .medium: return "Medium"
        case .thick: return "Thick"
        }
    }
}
