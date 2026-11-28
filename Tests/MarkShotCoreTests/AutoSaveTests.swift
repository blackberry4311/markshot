import Testing
import Foundation
import CoreGraphics
@testable import MarkShotCore

@Suite struct AutoSaveTests {
    private func content(edited: Bool) -> DocumentContent {
        var doc = MarkupDocument(image: TestImage.solid(width: 100, height: 100, r: 255, g: 255, b: 255), scale: 2)
        if edited { doc.cropRect = CGRect(x: 0, y: 0, width: 50, height: 50) }
        return DocumentContent(doc)
    }

    @Test func captureIsSavedEvenUnedited() {
        #expect(AutoSaveRule.shouldSave(isCapture: true, current: content(edited: false), savedToFile: nil))
    }

    @Test func copiedCaptureIsStillSaved() {
        #expect(AutoSaveRule.shouldSave(isCapture: true, current: content(edited: true), savedToFile: nil))
    }

    @Test func uneditedOpenedImageIsNotSaved() {
        #expect(!AutoSaveRule.shouldSave(isCapture: false, current: content(edited: false), savedToFile: nil))
    }

    @Test func editedOpenedImageIsSaved() {
        #expect(AutoSaveRule.shouldSave(isCapture: false, current: content(edited: true), savedToFile: nil))
    }

    @Test func alreadySavedContentIsNotSavedAgain() {
        for isCapture in [true, false] {
            let c = content(edited: true)
            #expect(!AutoSaveRule.shouldSave(isCapture: isCapture, current: c, savedToFile: c))
        }
        let empty = content(edited: false)
        #expect(!AutoSaveRule.shouldSave(isCapture: true, current: empty, savedToFile: empty))
    }

    @Test func changedAfterSaveIsSavedAgain() {
        #expect(AutoSaveRule.shouldSave(isCapture: true, current: content(edited: true), savedToFile: content(edited: false)))
        #expect(AutoSaveRule.shouldSave(isCapture: false, current: content(edited: true), savedToFile: content(edited: false)))
    }

    private let home = URL(fileURLWithPath: "/Users/me")

    @Test func locationPreferenceUsedWhenDirectory() {
        let url = ScreenshotLocation.resolve(preference: "/tmp/shots", home: home, isDirectory: { _ in true })
        #expect(url == URL(fileURLWithPath: "/tmp/shots"))
    }

    @Test func tildeExpands() {
        let url = ScreenshotLocation.resolve(preference: "~/Pictures/Shots", home: home, isDirectory: { _ in true })
        #expect(url == home.appendingPathComponent("Pictures/Shots"))
    }

    @Test func missingOrNotDirectoryFallsBackToDesktop() {
        let desktop = home.appendingPathComponent("Desktop")
        #expect(ScreenshotLocation.resolve(preference: nil, home: home, isDirectory: { _ in true }) == desktop)
        #expect(ScreenshotLocation.resolve(preference: "", home: home, isDirectory: { _ in true }) == desktop)
        #expect(ScreenshotLocation.resolve(preference: "/tmp/file.txt", home: home, isDirectory: { _ in false }) == desktop)
    }

    private let dir = URL(fileURLWithPath: "/shots")
    private let name = "Screenshot 2026-11-28 at 10.15.32.png"

    @Test func uniqueNameUsesNameWhenFree() {
        #expect(UniqueFileName.url(in: dir, name: name, exists: { _ in false }) == dir.appendingPathComponent(name))
    }

    @Test func uniqueNameSkipsTakenNames() {
        let taken: Set<String> = [name, "Screenshot 2026-11-28 at 10.15.32 (2).png"]
        let url = UniqueFileName.url(in: dir, name: name, exists: { taken.contains($0.lastPathComponent) })
        #expect(url.lastPathComponent == "Screenshot 2026-11-28 at 10.15.32 (3).png")
        #expect(url.deletingLastPathComponent().path == "/shots")
    }

    @Test func saveLocationUsesTheChosenFolder() {
        let fallback = URL(fileURLWithPath: "/Users/me/Desktop")
        let chosen = SaveLocation.resolve(customPath: "/Volumes/Shots", fallback: fallback, isDirectory: { _ in true })
        #expect(chosen == SaveLocation.Resolved(url: URL(fileURLWithPath: "/Volumes/Shots", isDirectory: true),
                                                customMissing: false))
    }

    @Test func saveLocationExpandsTilde() {
        let resolved = SaveLocation.resolve(customPath: "~/Shots", fallback: URL(fileURLWithPath: "/x"),
                                            isDirectory: { _ in true })
        #expect(!resolved.url.path.contains("~") && resolved.url.lastPathComponent == "Shots")
    }

    @Test func saveLocationFallsBackWhenMissingOrUnset() {
        let fallback = URL(fileURLWithPath: "/Users/me/Desktop")
        let missing = SaveLocation.resolve(customPath: "/Volumes/Gone", fallback: fallback, isDirectory: { _ in false })
        #expect(missing == SaveLocation.Resolved(url: fallback, customMissing: true))
        for unset in [nil, ""] as [String?] {
            #expect(SaveLocation.resolve(customPath: unset, fallback: fallback, isDirectory: { _ in true })
                    == SaveLocation.Resolved(url: fallback, customMissing: false))
        }
    }
}
