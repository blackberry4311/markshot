# MarkShot — Design

*Working name; easy to change. Date: 2026-11-27.*

## Intent

A small native macOS menu bar app for one person's daily work: grab a
screenshot, mark it up quickly (arrows, boxes, numbered steps, text,
highlights), and paste it into a bug report or Jira ticket. The aim is to
go from "I see the bug" to "annotated image is in the ticket" in a few
seconds.

## Goals

- Lives in the menu bar only (no Dock icon while idle).
- Capture modes: **full screen**, **window**, **region**.
- After each capture, the image opens in an **editor window**.
- Annotation tools: arrow, rectangle, ellipse, line, text, callout,
  numbered step marker, highlighter, pixelate/redact, crop.
- Annotations stay editable (move, resize, recolor, delete) until export.
- Primary output: **copy to clipboard** (paste straight into Jira).
  Secondary: **save as PNG**.
- Fast and small: a few MB, near-instant launch, editor opens in < 1 s
  after capture.

## Non-goals (v1)

- Scrolling / panoramic capture (maybe later).
- Screen recording, video or GIF.
- Cloud upload, share links, or Jira/Slack integration.
- Capture history or library.
- OCR, auto-redaction, or AI features.
- Mac App Store distribution or sandboxing.
- Multi-user features, settings sync, or localization.

## Anti-goals (a failure even if it works)

- Slow or heavy: an Electron-like footprint, or a capture-to-editor
  delay you notice.
- Annotations flattened into the image before export, so a misplaced
  arrow can't be fixed.
- Copied images that come out blurry (wrong Retina scale) or have the
  wrong size when pasted into Jira.
- Many third-party dependencies.

## Constraints

- Machine: macOS 26, Xcode 26. **Deployment target: macOS 14 (Sonoma)**
  so modern SwiftUI (`MenuBarExtra`, `@Observable`) is available. *(My call.)*
- Needs the Screen Recording permission. macOS prompts on first capture.
- Not sandboxed: the app runs the system `screencapture` tool. Built
  locally for personal use, so this is fine.
- **Signing: "Apple Development" certificate** from the user's Apple ID
  signed in to Xcode (free account is fine). A stable signature keeps the
  Screen Recording permission across rebuilds. Install by copying the built
  app to `/Applications`. *(Decided by user.)*

## Approaches considered

1. **Native Swift (SwiftUI + AppKit). Chosen.** Smallest and fastest,
   uses system capture UI, feels native. Cost: the annotation canvas is
   custom code you maintain in Swift.
2. **Tauri (Rust + web canvas, e.g. Konva).** Quicker to build the editor
   if you know TypeScript. Cost: 10–20 MB, three languages, less native feel.
3. **Electron.** Rejected: 150 MB+ and slow to start, which goes against
   "lightweight".

The user picked **1, native Swift**.

## Design

### App shell

- SwiftUI `App` with a `MenuBarExtra`. `LSUIElement = YES`, so there's
  no Dock icon by default.
- Menu items: Capture Region, Capture Window, Capture Full Screen,
  divider, Open Image… (annotate an existing file; cheap to add), Quit.
- While an editor window is open, switch the activation policy to
  `.regular` so the window can take focus and show in Cmd-Tab. Switch
  back to `.accessory` when the last editor window closes. *(My call.)*
- **One global hotkey**, default **Ctrl-Shift-4**, for Capture Region.
  Registered with Carbon `RegisterEventHotKey`, so no dependency. The key
  isn't configurable in v1. *(My call.)*

### Capture

Run `/usr/sbin/screencapture` with `Process`, writing a PNG to a temp file:

| Mode | Flags |
|------|-------|
| Region | `-i -s -x` (interactive selection, no sound) |
| Window | `-i -w -o -x` (window pick, no shadow) |
| Full screen | `-x -m` (main display only, v1) |

- If the user cancels (Esc), no file is written. Do nothing quietly.
- Load the PNG as `CGImage` at full pixel resolution. Keep the
  screen scale factor (pixels ÷ points) for the image's display size.
- Check the permission before capturing with `CGPreflightScreenCaptureAccess()`
  (and `CGRequestScreenCaptureAccess()` the first time), because without it
  `screencapture` silently returns only the desktop rather than failing.
  If permission is missing, show a short alert with a button that opens
  System Settings → Privacy & Security → Screen Recording. *(My call.)*
- "Open Image…" files use their own DPI metadata for scale, defaulting to 1×.

### Editor window

One `NSWindow` per capture, so several can be open at once.

```
┌──────────────────────────────────────────────────────────────┐
│ [↖ Select][→][▭][◯][／][T][💬][①][▮ Hi][▦ Blur][⌗ Crop] │ ● ● ● ● │ ━ ━━ │ ⎘ Copy  ⤓ Save │
├──────────────────────────────────────────────────────────────┤
│                                                              │
│                 screenshot + annotations                     │
│              (scaled to fit, zoom with ⌘+/⌘−)                │
│                                                              │
└──────────────────────────────────────────────────────────────┘
```

- Toolbar in SwiftUI. Canvas is an AppKit `NSView` subclass (better mouse
  handling, cursors, hit-testing and inline text editing), hosted with
  `NSViewRepresentable`. *(My call.)*
- Window opens sized to the image (capped to ~85% of the screen),
  centered, and in front.
- Zoom: fit by default; ⌘+ / ⌘− / ⌘0. Scroll when zoomed in.

### Annotation model

- Document = base `CGImage` + ordered list of `Annotation` values + crop rect.
- Annotation kinds: `arrow`, `line`, `rect`, `ellipse`, `text`, `callout`,
  `step`, `highlight`, `pixelate`.
- Each has a geometry **in image pixel coordinates**, so it doesn't depend
  on zoom, plus a style (color, stroke width; font size for text).
- **One renderer** (Core Graphics) draws annotations both on screen and in
  export, so what you see is what you paste.
- Undo/redo through `UndoManager` on document changes.

### Tools and behavior

| Tool | Key | Behavior |
|------|-----|----------|
| Select | V | Click to select, drag to move, handles to resize, ⌫ to delete |
| Arrow | A | Drag start→end; filled arrowhead sized from stroke width |
| Line | L | Drag start→end |
| Rectangle | R | Drag; Shift = square |
| Ellipse | O | Drag; Shift = circle |
| Text | T | Click to place, type inline; Esc/click-away to commit |
| Callout | C | Drag a rounded box with text; tail points to a drag-adjustable spot |
| Step | N | Click to drop a filled numbered circle; numbers auto-increment 1,2,3…; deleting one renumbers the rest |
| Highlight | H | Drag a translucent (≈35%) rectangle, multiply blend, like a marker |
| Pixelate | B | Drag a region; pixelates the base image under it (for redacting customer data) |
| Crop | K | Drag crop rect, Enter to apply; stays editable (crop is not destructive until export) |

- Palette: 6 fixed colors (red default, orange, yellow, green, blue, black)
  plus 3 stroke widths. Applies to the selected annotation or the next one.
- Defaults that look good with no setup: red, medium stroke, white text on
  a colored callout/step background, a slight drop shadow on shapes so they
  stand out on any screenshot. *(My calls.)*
- Pixelate and highlight were not in the original request. I added them
  because bug-report screenshots often contain customer data and need
  emphasis. *(My call.)*

### Export

- **⌘C / Copy button:** flatten (base image + annotations, cropped) to
  PNG at **full pixel resolution (2× on Retina)**, and put it on
  `NSPasteboard` as PNG and TIFF. Also write 144 dpi into the PNG metadata
  so apps that respect it show the image at its on-screen size.
- **⌥⌘C / "Copy 1×" (button menu):** same, but downscaled to point size
  (pixels ÷ scale, high-quality interpolation), at 72 dpi. Pastes at the
  size it looked on screen. *(Decided by user: offer both.)*
- Paste destinations vary; the user copies from the editor and pastes
  wherever they need it. Manual tests cover Jira Cloud in a browser and
  Slack, at both sizes. *(My call on test targets.)*
- **⌘S / Save:** `NSSavePanel`, default `~/Desktop/Screenshot YYYY-MM-DD at HH.mm.ss.png`.
- After a copy, show a brief "Copied" indicator. The window stays open.
- **⌘W:** close. Ask before discarding only if there are annotations that
  haven't been copied or saved. *(My call.)*

## Left to the builder

- Project layout (plain Xcode project is fine), file structure, naming.
- Hit-testing details, handle sizes, arrowhead geometry, pixelate block size.
- Exact colors, fonts (system font is fine), icons (SF Symbols).
- Test approach: unit tests for the model, step renumbering,
  coordinate transforms and export scale. Manual check for capture and UI.
