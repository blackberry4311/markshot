import Foundation

/// The global shortcut (if any) for each capture mode.
public struct CaptureHotkeys: Codable, Equatable, Sendable {
    public var region: HotkeyBinding?
    public var window: HotkeyBinding?
    public var fullScreen: HotkeyBinding?

    public init(region: HotkeyBinding? = nil, window: HotkeyBinding? = nil, fullScreen: HotkeyBinding? = nil) {
        self.region = region
        self.window = window
        self.fullScreen = fullScreen
    }

    /// What v0.5 shipped with: ⌃⇧4 for region capture only.
    public static let defaults = CaptureHotkeys(region: .regionDefault)

    public subscript(mode: CaptureMode) -> HotkeyBinding? {
        get {
            switch mode {
            case .region: return region
            case .window: return window
            case .fullScreen: return fullScreen
            }
        }
        set {
            switch mode {
            case .region: region = newValue
            case .window: window = newValue
            case .fullScreen: fullScreen = newValue
            }
        }
    }

    /// The mode currently using `binding`, if any.
    public func owner(of binding: HotkeyBinding) -> CaptureMode? {
        CaptureMode.allCases.first { self[$0] == binding }
    }

    public enum AssignResult: Equatable {
        case ok(CaptureHotkeys)
        case invalid
        case taken(by: CaptureMode)
    }

    /// Sets (or, with nil, clears) a mode's shortcut, refusing unusable or already-used bindings.
    public func assigning(_ binding: HotkeyBinding?, to mode: CaptureMode) -> AssignResult {
        var updated = self
        if let binding {
            guard binding.isValid else { return .invalid }
            if let owner = owner(of: binding), owner != mode { return .taken(by: owner) }
        }
        updated[mode] = binding
        return .ok(updated)
    }

    /// Takes over the macOS screenshot shortcuts (⇧⌘4 region, ⇧⌘3 full screen). Window keeps its shortcut unless
    /// that is one of those two keys.
    public func applyingMacOSPreset() -> CaptureHotkeys {
        var result = self
        result.region = .macOSRegion
        result.fullScreen = .macOSFullScreen
        if let window, window == .macOSRegion || window == .macOSFullScreen {
            result.window = nil
        }
        return result
    }
}

/// Persists `CaptureHotkeys` as JSON in `UserDefaults`.
public struct HotkeySettingsStore {
    private static let key = "captureHotkeys"
    private let defaults: UserDefaults

    public init(defaults: UserDefaults) {
        self.defaults = defaults
    }

    public func load() -> CaptureHotkeys {
        guard let data = defaults.data(forKey: Self.key),
              let hotkeys = try? JSONDecoder().decode(CaptureHotkeys.self, from: data)
        else { return .defaults }
        return hotkeys
    }

    public func save(_ hotkeys: CaptureHotkeys) {
        guard let data = try? JSONEncoder().encode(hotkeys) else { return }
        defaults.set(data, forKey: Self.key)
    }
}
