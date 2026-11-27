import Foundation
import Testing
@testable import MarkShotCore

@Suite struct SystemScreenshotShortcutsTests {
    @Test func missingEntryCountsAsEnabledDefault() {
        let enabled = SystemScreenshotShortcuts.enabledBindings(from: [:])
        #expect(enabled[.saveArea] == HotkeyBinding(keyCode: 21, modifiers: [.command, .shift]))
        #expect(enabled.count == 5)
        #expect(Set(enabled.keys) == Set(SystemScreenshotShortcut.allCases))
    }

    @Test func nilDictionaryMeansAllDefaults() {
        let enabled = SystemScreenshotShortcuts.enabledBindings(from: nil)
        #expect(enabled.count == 5)
        for shortcut in SystemScreenshotShortcut.allCases {
            #expect(enabled[shortcut] == shortcut.defaultBinding)
        }
    }

    @Test func defaultsMatchMacOS() {
        #expect(SystemScreenshotShortcut.saveScreen.defaultBinding == .macOSFullScreen)
        #expect(SystemScreenshotShortcut.copyArea.defaultBinding
            == HotkeyBinding(keyCode: 21, modifiers: [.control, .shift, .command]))
        #expect(SystemScreenshotShortcut.options.defaultBinding
            == HotkeyBinding(keyCode: 23, modifiers: [.shift, .command]))
        #expect(SystemScreenshotShortcut.options.title == "Screenshot and recording options")
    }

    @Test func disabledEntryIsOmitted() {
        let enabled = SystemScreenshotShortcuts.enabledBindings(from: ["30": ["enabled": false]])
        #expect(enabled[.saveArea] == nil)
        #expect(enabled.count == 4)
    }

    @Test func remappedEntryUsesItsParameters() {
        let hotKeys: [String: Any] = [
            "30": ["enabled": true, "value": ["parameters": [65535, 18, 1179648], "type": "standard"]],
        ]
        let enabled = SystemScreenshotShortcuts.enabledBindings(from: hotKeys)
        #expect(enabled[.saveArea] == HotkeyBinding(keyCode: 18, modifiers: [.command, .shift]))
    }

    @Test func malformedEnabledEntryFallsBackToDefault() {
        let hotKeys: [String: Any] = [
            "30": ["enabled": true, "value": ["parameters": [65535]]],
            "31": ["enabled": true],
            "28": ["enabled": true, "value": ["parameters": [65535, 20, 1 << 22]]],
        ]
        let enabled = SystemScreenshotShortcuts.enabledBindings(from: hotKeys)
        #expect(enabled[.saveArea] == SystemScreenshotShortcut.saveArea.defaultBinding)
        #expect(enabled[.copyArea] == SystemScreenshotShortcut.copyArea.defaultBinding)
        #expect(enabled[.saveScreen] == SystemScreenshotShortcut.saveScreen.defaultBinding)
    }

    @Test func conflictFindsMacOSRegion() {
        let enabled = SystemScreenshotShortcuts.enabledBindings(from: nil)
        #expect(SystemScreenshotShortcuts.conflict(for: .macOSRegion, in: enabled) == .saveArea)
        #expect(SystemScreenshotShortcuts.conflict(for: .regionDefault, in: enabled) == nil)
    }

    @Test func plistBridgedValuesAreParsed() throws {
        let source: [String: Any] = [
            "30": ["enabled": true, "value": ["parameters": [65535, 18, 1179648], "type": "standard"]],
            "31": ["enabled": false, "value": ["parameters": [65535, 21, 1441792], "type": "standard"]],
        ]
        let data = try PropertyListSerialization.data(fromPropertyList: source, format: .binary, options: 0)
        let object = try PropertyListSerialization.propertyList(from: data, options: [], format: nil)
        let hotKeys = try #require(object as? [String: Any])
        let enabled = SystemScreenshotShortcuts.enabledBindings(from: hotKeys)
        #expect(enabled[.saveArea] == HotkeyBinding(keyCode: 18, modifiers: [.command, .shift]))
        #expect(enabled[.copyArea] == nil)
        #expect(enabled.count == 4)
    }

    @Test func conflictPicksLowestRawValueWhenSeveralMatch() {
        let shared = HotkeyBinding(keyCode: 18, modifiers: [.command, .shift])
        var enabled = SystemScreenshotShortcuts.enabledBindings(from: nil)
        enabled[.copyArea] = shared
        enabled[.saveScreen] = shared
        enabled[.options] = shared
        #expect(SystemScreenshotShortcuts.conflict(for: shared, in: enabled) == .saveScreen)
    }
}
