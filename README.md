# MarkShot

A lightweight macOS menu bar app for taking a screenshot, annotating it, and pasting it into a bug report or ticket in a few seconds.

- **Capture:** region, window or full screen (the display the mouse is on), using the system's own picker and shutter sound.
- **Annotate:** arrows, lines, rectangles, ellipses, text, callouts, numbered steps, highlighter, pixelate (for redacting) and crop. Everything stays editable until you export.
- **Export:**
  - **⌘C** copies at full Retina resolution.
  - **⌥⌘C** copies at 1×, so the image pastes at the size it looked on screen.
  - **⌘S** saves a PNG.
  - **Share** opens the macOS share picker (AirDrop, Messages, Mail, Notes…) with the annotated PNG.
- **Delete:** the trash button (⌘⌫) throws a capture away at once: no question, and nothing saved, even with auto-save on.
- **Floating thumbnail:** after a capture, a small preview floats in the bottom-right corner, like the macOS screenshot tool. Click it to annotate, drag it into another app, right-click it for Copy, Save…, Share… or Delete, or ignore it.
- **Auto-save (optional):** save each screenshot as a PNG when you close its editor, like the macOS screenshot tool.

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
| Capture Region | **⌃⇧4** (global; configurable in Settings) |
| Capture Window | none by default (configurable in Settings) |
| Capture Full Screen | none by default (configurable in Settings) |
| Open Image… | ⌘O |
| Settings… | ⌘, |
| Quit | ⌥⌘Q while a MarkShot window is open |

Each capture shows a [floating thumbnail](#floating-thumbnail); click it to open the editor. With **Show floating thumbnail after a capture** off in Settings, each capture opens an editor window straight away.

### Floating thumbnail

After a capture, a preview of it slides in at the bottom-right of the screen you captured on (the screen the mouse was on when the capture finished). It never takes focus from the app you are working in, and it shows on every Space and over full-screen apps.

- **Click** it: it goes away and the editor opens for that capture.
- **Ignore** it: after 5 seconds it goes away. Holding the mouse over it pauses the timer; moving away restarts it.
- **×** (top-left, shown while the mouse is over it) or **swipe it right** (drag it more than about 60 pt to the right; a shorter swipe springs back) makes it go away at once.
- **Drag it** (in any direction but right) into Finder, Slack, a browser upload field or any app that takes images: it drops a PNG named like a saved screenshot (`Screenshot <capture time>.png`). After the drop the thumbnail goes away (by the rule below); if you cancel the drag, it comes back.
- **Right-click** (or Control-click) it for a menu. The timer is paused while the menu, or anything it opens, is up.
  - **Open in Editor**: the same as a click.
  - **Copy**: copies the image at full resolution (as ⌘C in the editor), then the thumbnail goes away by the rule below.
  - **Save…**: a save panel opens at the save folder with the capture time as the name. After saving, the thumbnail goes away and is not auto-saved again; cancel keeps it.
  - **Share…**: the macOS share picker. After you choose a service and it shares the image the thumbnail goes away by the rule below; closing the picker, or choosing a service and then cancelling its own sheet, keeps it.
  - **Delete**: discards the capture; it is never saved.
- What happens when it goes away without a click follows **Save screenshots when closing the editor**: on, the capture is saved to the save folder with its capture time as the name (the same folder and naming as auto-save); off, it is discarded. If the save fails, the editor opens with the capture and says why, so nothing is lost.
- Several captures stack upward from the corner, newest at the bottom. When the next one wouldn't fit, the oldest goes away (saved or discarded as above).
- Quitting MarkShot resolves the thumbnails the same way, once the quit is certain. With auto-save on, thumbnails are saved first, before editors; if anything then fails and the quit is cancelled, those thumbnails stay saved (a thumbnail that can't be saved opens in the editor instead). With auto-save off, thumbnails are discarded only once you confirm Quit; Cancel keeps them.

### Settings

Open **Settings…** (⌘,) from the menu bar icon, or from the MarkShot menu while an editor is open.

- **Capture shortcuts.** Region, Window and Full Screen each have a shortcut field. Click it and type the new shortcut. **Esc** cancels; **⌫** clears it (so does the × button). A shortcut needs at least one of ⌘, ⌃ or ⌥, and two actions can't share one. While you record, MarkShot's own shortcuts are paused, so pressing the current one doesn't start a capture. If another app already holds a shortcut, a warning says so.
- A shortcut macOS still owns (for example ⇧⌘5) can't be typed into a recorder until you turn that macOS shortcut off first in System Settings → Keyboard → Keyboard Shortcuts → Screenshots; for ⇧⌘4 and ⇧⌘3 you can use the **Use macOS Screenshot Keys** button instead.
- **Use macOS Screenshot Keys (⇧⌘4, ⇧⌘3)** sets Region to ⇧⌘4 and Full Screen to ⇧⌘3. macOS keeps these for itself until you turn its own shortcuts off: open System Settings → Keyboard → Keyboard Shortcuts → Screenshots and untick "Save picture of selected area as a file" (⇧⌘4) and "Save picture of screen as a file" (⇧⌘3). Until then a warning under the shortcut names the macOS shortcut, with an **Open Keyboard Settings…** button. The warning goes away when you come back to the Settings window. MarkShot never changes system settings itself.
- **Launch at login** starts MarkShot when you log in. If macOS asks you to allow it, the window says so and **Open Login Items…** takes you to System Settings → General → Login Items.
- **Show icon in menu bar** hides or shows the camera icon. With the icon hidden, open MarkShot again from Applications or Spotlight to get Settings back (this also works while it is running, as long as no editor or Settings window is open; with one open, opening MarkShot again just brings it forward). The shortcuts keep working without the icon.
- **Show floating thumbnail after a capture** (on by default) shows a [floating thumbnail](#floating-thumbnail) after each capture instead of opening the editor straight away. The caption under it says what happens to a thumbnail you ignore: "If you ignore it, it’s saved to <folder>." with auto-save on, or "If you ignore it, it’s discarded. Turn on ‘Save screenshots when closing the editor’ to keep it." with it off.
- **Save screenshots when closing the editor** (off by default) saves each screenshot as a PNG when you close its editor, like the macOS screenshot tool:
  - **Folder (Save to:)**: by default the macOS screenshot location (set in macOS's ⇧⌘5 → Options), if that folder exists; otherwise your Desktop. **Save to:** under the switch picks another folder with **Choose…** (and switches back with **macOS Screenshot Folder**); MarkShot never changes the macOS setting. The same folder is used by the floating thumbnail and by the editor's and thumbnail's **Save…** panels. If the chosen folder isn't there (an unplugged drive), MarkShot saves to the macOS screenshot folder instead and Settings says so. The captions show the folder, and are updated when you come back to the Settings window.
  - **Name:** `Screenshot yyyy-MM-dd at HH.mm.ss.png`, with the capture time for captures (the moment of the shot, to the second) and the closing time for opened images. If the name is taken, ` (2)`, ` (3)`… is added; nothing is overwritten.
  - **Captures** are always saved, even untouched or already copied. **Opened images** (Open Image…) are saved only if you annotated or cropped them, always as a new file; the original is never changed. Nothing is saved again if you already saved the same content with ⌘S.
  - With it on, closing (⌘W, close button) and quitting save without asking. If a save fails (for example the folder isn't writable), the window stays open and a sheet says why and which folder; on quit, the screenshots that saved close, the ones that didn't stay open, and MarkShot doesn't quit.
  - The first auto-save to Desktop, Documents or Downloads makes macOS ask for access; you can change it later in System Settings → Privacy & Security → Files and Folders.
  - With it off, closing and quitting ask first when there are changes you haven't copied or saved, as before.

### Sharing

The **Share** button in the editor toolbar (after Save) opens the standard macOS share picker (AirDrop, Messages, Mail, Notes…) with the annotated screenshot as a full-resolution PNG, named like the macOS screenshot tool. Sharing to a service counts as exported, so closing the editor afterwards doesn't ask about unsaved changes; cancelling the picker doesn't. The shared copy lives in a temporary folder that MarkShot removes the next time it launches.

### Editor tools

| Tool | Key | | Tool | Key |
|---|---|---|---|---|
| Select | V | | Text | T |
| Arrow | A | | Callout | C |
| Line | L | | Step (1, 2, 3…) | N |
| Pen | P | | Highlight | H |
| Rectangle | R | | Pixelate | B |
| Ellipse | O | | Crop | K (Enter applies, ⌫ then Enter removes) |

- Hold **Shift** to make squares and circles, or to snap lines and arrows to 45°.
- The pen draws freehand; each stroke is one shape you can select, move, recolour or delete.
- The highlighter has its own colour, yellow by default. All other tools share one colour.
- Colours: six one-click swatches (red, orange, yellow, green, blue, black), then a rainbow **custom** swatch. Clicking it opens the macOS colour panel right under the swatch (wheel, sliders, hex, your saved colours, and an eyedropper to match a colour already in the screenshot); each pick recolours the selection, or sets the colour for the next shape, as one undo step. The custom swatch then shows your last custom colour, kept across editors and launches, so one click reuses it. The panel works for the editor you're in and closes with it.
- Callout text and step numbers are white, or dark on a light colour (yellow, or a light custom colour), so they stay readable.

### Editor shortcuts

| Action | Shortcut |
|---|---|
| Copy (full resolution) | ⌘C |
| Copy at 1× | ⌥⌘C |
| Save PNG | ⌘S |
| Undo / Redo | ⌘Z / ⇧⌘Z (while typing, these undo the typing) |
| Zoom in / out / fit | ⌘+ / ⌘− / ⌘0 |
| Delete selection | ⌫ |
| Delete screenshot (captures only: closes without saving or asking, even with auto-save on) | ⌘⌫ (or the trash button; while typing, ⌘⌫ deletes to the start of the line) |
| Close | ⌘W (asks first if there are changes you haven't copied or saved; saves instead when **Save screenshots when closing the editor** is on) |
| Close all MarkShot windows (keeps MarkShot in the menu bar) | ⌘Q |
| Quit MarkShot | ⌥⌘Q, the menu bar icon → Quit, or **Quit MarkShot** in Settings |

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
| `Sources/MarkShot/` | The app: menu bar, global shortcuts, Settings window, permission check, and the editor (canvas, toolbar, inline text editor). |
| `Tests/MarkShotCoreTests/` | Tests for the core library. |
| `scripts/` | `build-app.sh` (bundle, sign, install) and `make-icon.swift` (app icon). |
| `docs/superpowers/specs/` | Design documents for each version (v0.1–v0.12). |
| `docs/superpowers/plans/` | Implementation plans for each version. |
| `docs/manual-test-checklist.md` | Hand-test checklist for behaviour that needs a screen. |
| `docs/backlog.md` | Known small issues. |

The app UI isn't covered by automated tests. Use `docs/manual-test-checklist.md` after changes to the editor.

## TODO

- [ ] **Scrolling / panoramic capture** for long web pages and logs. This was deliberately left out of v0.1.
- [ ] **Distribution:** a Developer ID signature, notarization and a DMG, so the app can run on other Macs.
- [ ] **Keyboard shortcut and menu item for Share** (today it is only the toolbar button).
- [ ] **Recover a discarded capture.** With auto-save off, an ignored thumbnail is thrown away, and Delete (⌘⌫, one key away from ⌫) throws an editor's capture away with its annotations; a short "Undo" (or a recent-captures list in the menu bar) would make both safe.
- [ ] **Faster drawing with many large strokes.** The canvas redraws every annotation with its shadow on each drag event. With about 10 full-image scribbles, drawing the next one drops to about 5 fps. Cache the committed annotations in a bitmap during a drawing gesture and draw only the preview on top.
- [ ] **Readable plain Text on light colours.** Text annotations draw the colour on a white halo, so yellow or a light custom colour nearly vanishes; use a dark halo for light colours (v0.12 fixed callouts and steps only).
- [ ] **Run the manual checklist** (`docs/manual-test-checklist.md`, items 105–210 for v0.6–v0.12 and the ⌘Q change have not been checked by hand yet). First item 203: Full Screen on a second display relies on how `screencapture -D` numbers displays, which isn't documented.

### Done
- [x] Take over the macOS screenshot shortcuts (⇧⌘4 / ⇧⌘3), with a warning while macOS still owns them (v0.6).
- [x] Configurable global shortcuts for region, window and full-screen capture, in a Settings window (v0.6).
- [x] Launch at login, and show/hide the menu bar icon (v0.6).
- [x] Auto-save on close to the macOS screenshot folder, and a Share button (v0.7).
- [x] Floating thumbnail after a capture: click to annotate, ignore or swipe away to save or discard by the auto-save setting (v0.8).
- [x] Drag the floating thumbnail into another app, and a right-click menu on it (Open in Editor, Copy, Save…, Share…, Delete) (v0.8).
- [x] ⌘Q closes MarkShot's windows and keeps it in the menu bar; ⌥⌘Q, the menu bar Quit or the Settings button really quit.
- [x] Free draw (pen) tool, key P: smooth freehand strokes in the shared colour and width, each one selectable, movable and undoable; a click leaves a dot (v0.9).
- [x] Exact capture time in file names: the moment of the shot, not the moment MarkShot got the file; the editor's Save… also proposes it (v0.10).
- [x] Delete button in the editor (trash, ⌘⌫, File ▸ Delete Screenshot): throws a capture away without asking or saving (v0.10).
- [x] Any colour: a custom swatch opens the macOS colour panel (wheel, hex, eyedropper), and remembers the last custom colour (v0.11).
- [x] The colour panel opens right under the custom swatch (above it near the bottom of the screen), always on screen (v0.11.1).
- [x] Readable text on light colours: callout text and step numbers turn dark on light fills (yellow and light custom colours) (v0.12).
- [x] Full Screen captures the display the mouse is on, not always the main one; the floating thumbnail then shows on the captured screen too (v0.12).
- [x] Own save folder: **Save to:** in Settings (macOS screenshot folder, or Choose…), used by auto-save, the thumbnail and both Save… panels (v0.12).
