import Foundation
import Testing
@testable import MarkShotCore

@Suite struct CaptureHotkeysTests {
    private let cmdShift3 = HotkeyBinding.macOSFullScreen

    private func withStore(_ body: (HotkeySettingsStore, UserDefaults) -> Void) {
        let name = "markshot.tests.\(UUID())"
        let defaults = UserDefaults(suiteName: name)!
        body(HotkeySettingsStore(defaults: defaults), defaults)
        defaults.removePersistentDomain(forName: name)
    }

    @Test func validityNeedsCommandControlOrOption() {
        #expect(!HotkeyBinding(keyCode: 0, modifiers: [.shift]).isValid)
        #expect(!HotkeyBinding(keyCode: 0, modifiers: []).isValid)
        #expect(HotkeyBinding(keyCode: 0, modifiers: [.command]).isValid)
        #expect(HotkeyBinding(keyCode: 0, modifiers: [.control, .shift]).isValid)
        #expect(HotkeyBinding(keyCode: 0, modifiers: [.option]).isValid)
    }

    @Test func carbonModifiersForControlShift() {
        #expect(HotkeyBinding.regionDefault.carbonModifiers == 0x1200)
        #expect(HotkeyBinding.macOSRegion.carbonModifiers == 0x0300)
    }

    @Test func modifierSymbolsOrder() {
        let all = HotkeyBinding(keyCode: 0, modifiers: [.command, .shift, .option, .control])
        #expect(all.modifierSymbols == "⌃⌥⇧⌘")
        #expect(HotkeyBinding.macOSRegion.modifierSymbols == "⇧⌘")
    }

    @Test func defaultsMatchV05() {
        #expect(CaptureHotkeys.defaults.region == .regionDefault)
        #expect(CaptureHotkeys.defaults.window == nil)
        #expect(CaptureHotkeys.defaults.fullScreen == nil)
    }

    @Test func assignRejectsInvalid() {
        let bad = HotkeyBinding(keyCode: 5, modifiers: [.shift])
        #expect(CaptureHotkeys.defaults.assigning(bad, to: .window) == .invalid)
    }

    @Test func assignRejectsTakenByOtherMode() {
        #expect(CaptureHotkeys.defaults.assigning(.regionDefault, to: .window) == .taken(by: .region))
    }

    @Test func assignSameBindingToSameModeIsOk() {
        #expect(CaptureHotkeys.defaults.assigning(.regionDefault, to: .region) == .ok(.defaults))
    }

    @Test func assignFreeValidBindingSetsOnlyThatMode() {
        let binding = HotkeyBinding(keyCode: 13, modifiers: [.command, .option])
        guard case .ok(let result) = CaptureHotkeys.defaults.assigning(binding, to: .window) else {
            Issue.record("expected .ok")
            return
        }
        #expect(result.window == binding)
        #expect(result.region == CaptureHotkeys.defaults.region)
        #expect(result.fullScreen == CaptureHotkeys.defaults.fullScreen)
    }

    @Test func keyModifiersEncodeAsSingleInt() throws {
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        let json = String(decoding: try encoder.encode(HotkeyBinding.regionDefault), as: UTF8.self)
        #expect(json.contains("\"modifiers\":10"))
        #expect(json.contains("\"keyCode\":21"))
    }

    @Test func assignNilClears() {
        guard case .ok(let result) = CaptureHotkeys.defaults.assigning(nil, to: .region) else {
            Issue.record("expected .ok")
            return
        }
        #expect(result.region == nil)
    }

    @Test func macOSPresetSetsRegionAndFullScreenKeepsWindow() {
        let window = HotkeyBinding(keyCode: 13, modifiers: [.control, .option])
        var hotkeys = CaptureHotkeys.defaults
        hotkeys[.window] = window
        let result = hotkeys.applyingMacOSPreset()
        #expect(result.region == .macOSRegion)
        #expect(result.fullScreen == .macOSFullScreen)
        #expect(result.window == window)
    }

    @Test func macOSPresetClearsWindowIfItHeldPresetKey() {
        var hotkeys = CaptureHotkeys.defaults
        hotkeys[.window] = cmdShift3
        #expect(hotkeys.applyingMacOSPreset().window == nil)
    }

    @Test func saveThenLoadRoundTrips() {
        withStore { store, _ in
            var hotkeys = CaptureHotkeys.defaults
            hotkeys[.window] = HotkeyBinding(keyCode: 13, modifiers: [.command, .option])
            hotkeys[.region] = nil
            store.save(hotkeys)
            #expect(store.load() == hotkeys)
        }
    }

    @Test func loadWithoutDataGivesDefaults() {
        withStore { store, _ in
            #expect(store.load() == .defaults)
        }
    }

    @Test func loadCorruptDataGivesDefaults() {
        withStore { store, defaults in
            defaults.set(Data("nope".utf8), forKey: "captureHotkeys")
            #expect(store.load() == .defaults)
        }
    }
}
