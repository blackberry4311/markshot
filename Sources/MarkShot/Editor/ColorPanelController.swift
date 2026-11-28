import AppKit
import Observation
import MarkShotCore

/// The last colour picked in the macOS colour panel, shown in the toolbar's custom swatch. Shared by every
/// editor and kept across launches (`UserDefaults` key `customColor`, `[Double]` r, g, b in sRGB).
@MainActor @Observable
final class CustomColor {
    static let shared = CustomColor()
    private static let key = "customColor"

    /// Nil until a colour has been picked in the panel.
    var last: StyleColor? {
        didSet {
            guard let last else { return UserDefaults.standard.removeObject(forKey: Self.key) }
            UserDefaults.standard.set([Double(last.red), Double(last.green), Double(last.blue)], forKey: Self.key)
        }
    }

    private init() {
        if let c = UserDefaults.standard.array(forKey: Self.key) as? [Double], c.count == 3 {
            last = StyleColor(red: c[0], green: c[1], blue: c[2])
        }
    }
}

extension StyleColor {
    /// Any `NSColor` (Display P3, grey, catalogue…) converted to sRGB, clamped, and rounded to 8 bits (so a
    /// typed hex, or a preset's, comes back exactly). Nil for a colour that has no RGB form (a pattern).
    init?(_ color: NSColor) {
        guard let srgb = color.usingColorSpace(.sRGB) else { return nil }
        self = StyleColor(red: srgb.redComponent, green: srgb.greenComponent, blue: srgb.blueComponent).roundedTo8Bit
    }
}

/// Routes the shared macOS colour panel to one editor: the one that opened it, then whichever editor becomes
/// key while it is open. A pick goes to `EditorWindowController.applyPanelColor(_:)`. The panel reports a pick
/// on mouse-up (`isContinuous = false`), so one pick is one undo step; it has no opacity slider.
@MainActor
final class ColorPanelController: NSObject {
    static let shared = ColorPanelController()

    private weak var editor: EditorWindowController?
    /// True while the panel's colour is being set from code, so that never counts as a pick.
    private var isSettingColor = false
    /// The colour last set from code, until the next action: an action for it that arrives late (after
    /// `isSettingColor` is reset) is not a pick either.
    private var colorSetFromCode: StyleColor?

    private override init() { super.init() }

    /// Opens the panel for `editor`. A panel that isn't showing yet opens next to `anchor` (the custom swatch),
    /// centred under it, or above it when there's no room below (`PanelPlacement`); one already open stays
    /// where the user put it.
    func show(for editor: EditorWindowController, color: StyleColor, anchor: NSView?) {
        self.editor = editor
        let panel = NSColorPanel.shared
        panel.showsAlpha = false
        panel.isContinuous = false
        panel.setTarget(self)
        panel.setAction(#selector(colorChanged(_:)))
        isSettingColor = true
        panel.color = NSColor(cgColor: color.cgColor) ?? .red
        isSettingColor = false
        colorSetFromCode = StyleColor(panel.color)
        if !panel.isVisible, let anchor { place(panel, by: anchor) }
        panel.orderFront(nil)
    }

    private func place(_ panel: NSPanel, by anchor: NSView) {
        guard let window = anchor.window, let screen = window.screen ?? NSScreen.main else { return }
        let rect = window.convertToScreen(anchor.convert(anchor.bounds, to: nil))
        panel.setFrameOrigin(PanelPlacement.origin(panelSize: panel.frame.size, anchor: rect,
                                                   visibleFrame: screen.visibleFrame))
    }

    /// While the panel is open, picks go to the editor the user is working in.
    func editorBecameKey(_ editor: EditorWindowController) {
        guard NSColorPanel.sharedColorPanelExists, NSColorPanel.shared.isVisible else { return }
        self.editor = editor
    }

    /// The panel closes with the editor it works for.
    func editorWillClose(_ editor: EditorWindowController) {
        guard self.editor === editor else { return }
        self.editor = nil
        if NSColorPanel.sharedColorPanelExists { NSColorPanel.shared.orderOut(nil) }
    }

    @objc private func colorChanged(_ panel: NSColorPanel) {
        guard !isSettingColor, let color = StyleColor(panel.color) else { return }
        let fromCode = color == colorSetFromCode
        colorSetFromCode = nil
        guard !fromCode, let editor else { return }
        editor.applyPanelColor(color)
    }
}
