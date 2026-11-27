# MarkShot

A lightweight macOS menu bar app for taking a screenshot, annotating it, and pasting it into a bug report or ticket in a few seconds.

- **Capture:** region, window or full screen, using the system's own picker and shutter sound.
- **Annotate:** arrows, lines, rectangles, ellipses, text, callouts, numbered steps, highlighter, pixelate (for redacting) and crop. Everything stays editable until you export.
- **Export:**
  - **⌘C** copies at full Retina resolution.
  - **⌥⌘C** copies at 1×, so the image pastes at the size it looked on screen.
  - **⌘S** saves a PNG.

It is native Swift (SwiftUI + AppKit), with no third-party dependencies. The app is a few MB and starts instantly.

## Requirements

- macOS 14 (Sonoma) or later
- Xcode 26 (or a Swift 6 toolchain). The code builds in Swift 5 language mode.
- An **Apple Development** signing certificate (optional, but recommended; see [Signing](#signing))

## Build and install

```bash
scripts/build-app.sh            # builds build/MarkShot.app and signs it
scripts/build-app.sh --install  # also copies it to /Applications
open /Applications/MarkShot.app
```

On the first capture, macOS asks for **Screen Recording** permission. Turn MarkShot on in System Settings → Privacy & Security → Screen Recording, then reopen the app if macOS asks you to.

Before reinstalling, quit the running copy (menu bar icon → Quit). Otherwise `open` just brings the old process to the front.

## Using it

Click the camera icon in the menu bar:

| Menu item | Shortcut |
|---|---|
| Capture Region | **Ctrl-Shift-4** (global) |
| Capture Window | — |
| Capture Full Screen | — |
| Open Image… | ⌘O |

Each capture opens an editor window.

### Editor tools

| Tool | Key | | Tool | Key |
|---|---|---|---|---|
| Select | V | | Callout | C |
| Arrow | A | | Step (1, 2, 3…) | N |
| Line | L | | Highlight | H |
| Rectangle | R | | Pixelate | B |
| Ellipse | O | | Crop | K (Enter applies, ⌫ then Enter removes) |
| Text | T | | | |

- Hold **Shift** to make squares and circles, or to snap lines and arrows to 45°.
- The highlighter has its own colour, yellow by default. All other tools share one colour.

### Editor shortcuts

| Action | Shortcut |
|---|---|
| Copy (full resolution) | ⌘C |
| Copy at 1× | ⌥⌘C |
| Save PNG | ⌘S |
| Undo / Redo | ⌘Z / ⇧⌘Z (while typing, these undo the typing) |
| Zoom in / out / fit | ⌘+ / ⌘− / ⌘0 |
| Delete selection | ⌫ |
| Close | ⌘W (asks first if there are changes you haven't copied or saved) |

## Signing

`scripts/build-app.sh` signs with the first **Apple Development** identity in your keychain. If there is none, it signs ad-hoc. Ad-hoc signatures change on every build, so macOS treats each build as a new app and forgets the Screen Recording permission.

To get a stable signature:

1. In Xcode → Settings → Accounts, select your Apple ID (a free Personal Team is fine), then click **Manage Certificates…**, then **+**, then **Apple Development**.
2. If `security find-identity -v -p codesigning` still shows `0 valid identities`, install Apple's intermediate certificate [AppleWWDRCAG3.cer](https://www.apple.com/certificateauthority/AppleWWDRCAG3.cer) into your login keychain. Double-click the file, or run `security import AppleWWDRCAG3.cer -k ~/Library/Keychains/login.keychain-db`.

If permission ever gets stuck: `tccutil reset ScreenCapture black.markshot.Markshot`, then capture again.

## Development

```bash
swift build        # debug build
swift test         # core test suite (Swift Testing)
swift scripts/make-icon.swift   # regenerate Resources/AppIcon.icns
```

| Path | What's there |
|---|---|
| `Sources/MarkShotCore/` | Pure logic with no UI: annotation model, geometry, renderer, export, capture wrapper, tools, shortcut table, unsaved-work rule. All of it is unit-tested. |
| `Sources/MarkShot/` | The app: menu bar, global hotkey, permission check, and the editor (canvas, toolbar, inline text editor). |
| `Tests/MarkShotCoreTests/` | Tests for the core library. |
| `scripts/` | `build-app.sh` (bundle, sign, install) and `make-icon.swift` (app icon). |
| `docs/superpowers/specs/` | Design documents for each version (v0.1–v0.5). |
| `docs/superpowers/plans/` | Implementation plans for each version. |
| `docs/manual-test-checklist.md` | Hand-test checklist for behaviour that needs a screen. |
| `docs/backlog.md` | Known small issues. |

The app UI isn't covered by automated tests. Use `docs/manual-test-checklist.md` after changes to the editor.

## TODO

- [ ] **Take over the standard macOS screenshot shortcuts.** Let MarkShot answer **⇧⌘4** (region), **⇧⌘3** (full screen) and **⇧⌘5**, instead of Ctrl-Shift-4.
  - macOS owns these shortcuts, so the user must first turn them off in System Settings → Keyboard → Keyboard Shortcuts → Screenshots. MarkShot can then register them with `RegisterEventHotKey`.
  - Detect whether the system shortcuts are still enabled. If they are, tell the user how to turn them off rather than failing silently. (Registration of a key combination the system holds may "succeed" but never fire.)
  - Keep Ctrl-Shift-4 as a fallback, or make it configurable (next item).
- [ ] **Configurable global hotkeys** in a small Settings window, for region, window and full-screen capture.
- [ ] **Hotkeys for window and full-screen capture**. Today only region capture has one.
- [ ] **Launch at login** (`SMAppService.mainApp`).
- [ ] **Full-screen capture on every display**, not just the main one.
- [ ] **Scrolling / panoramic capture** for long web pages and logs. This was deliberately left out of v0.1.
- [ ] **Distribution:** a Developer ID signature, notarization and a DMG, so the app can run on other Macs.
