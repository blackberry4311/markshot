# MarkShot — Manual test checklist

None of this has been run yet: the build agents had no screen and no Screen Recording permission. Core logic is covered by 250 automated tests (`swift test`).

**Before you start:** sign in to Xcode (Xcode → Settings → Accounts) so an Apple Development certificate exists; otherwise the app is signed ad-hoc and every rebuild can make Screen Recording look revoked. If that happens: `tccutil reset ScreenCapture black.markshot.Markshot`, then capture again and re-grant.

Setup:
1. Quit any running MarkShot first (menu bar icon ▸ Quit). A copy that is still running keeps the Ctrl-Shift-4 hotkey, and `open` may just bring that old copy to the front instead of starting the new build.
2. `scripts/build-app.sh --install && open /Applications/MarkShot.app`.
3. The bundle id is now `black.markshot.Markshot` (it was `dev.markshot.MarkShot`), so macOS treats this as a new app: expect to grant Screen Recording again on the first capture. The system prompt appears again (a relaunch may be needed).
4. Optional: remove the stale "MarkShot" row left by the old id in System Settings ▸ Privacy & Security ▸ Screen Recording (select it, then click −). `tccutil` can't do this once the old app is gone; it reports "No such bundle identifier".

Use a Retina display, plus a 1× display where noted.

**Shell and capture (Task 8)**
1. Each menu capture mode (Region, Window, Full Screen) opens an editor showing the image.
2. Esc during a region capture opens nothing and shows no alert.
3. Ctrl-Shift-4 starts a region capture, including with the menu closed right after launch.
4. **New:** Ctrl-Shift-4 while another app is frontmost (e.g. Safari): after the capture, the editor comes to the front and is key. Typing a tool letter (e.g. R) switches tools without clicking the window first.
5. A Retina capture shows at on-screen size (fit). The window is centred and at most 85% of the screen.
6. ⌘+ / ⌘= zoom in, ⌘− zooms out (scrolling when larger than the window), ⌘0 fits. These also show in the View menu.
7. The Dock icon and app menu appear while an editor is open and disappear after the last one closes.
8. Open Image… on a PNG opens an editor titled with the file name.
9. Without permission: the first capture shows the system prompt (after the bundle-id rename this happens once again, even if the old `dev.markshot.MarkShot` copy was granted). A later one shows the "Open System Settings" alert, and its button opens the Screen Recording pane.

**Tools, selection, undo (Task 9)**
10. Draw with every tool: arrow, line, rect, ellipse, highlight, pixelate, step, text, callout. The preview follows the drag, and the result stays selected with the tool still active.
11. Shift while dragging makes rect and ellipse square and snaps arrow and line to 45°.
12. Select tool (V): click selects, dragging the body moves, dragging a handle resizes (including past the opposite corner), ⌫ deletes, Esc deselects.
13. Each drag undoes in one step with ⌘Z, and ⇧⌘Z redoes. Undo and redo restore step numbers (e.g. after deleting step 2 of 3).
14. Changing color or width with a selection restyles it as one undo step, and new annotations in the same style group (the highlighter, or all other tools) use the new style. **New:** clicking the color that is already selected adds no undo step.
15. Pixelate makes text under it unreadable.
16. **New:** on a full-screen Retina capture, dragging over or near a pixelate region (drawing or moving shapes) feels responsive, with no visible lag.
17. **New:** shapes' drop shadow falls *below* the shapes (offset downward) on a 1× display and on Retina, in the editor and in the exported PNG.
18. A tiny click with the rect tool creates nothing.
19. Tool letter shortcuts work. ⌘-letter combinations do not switch tools.
20. The cursor is a crosshair for drawing tools and an arrow for select.
21. The toolbar fits (including the new Copy menu button) and the window can't be resized narrower than it.

**Text, callout, crop (Task 10)**
22. Text tool: click, type "Hello", Enter, "World", Esc. Two red bold lines appear exactly where the caret text was, with no jump. Undo removes it in one step ("Undo Add Text"), and redo restores it.
23. Text tool: click, then Esc or click elsewhere without typing. No annotation appears and Undo is unchanged.
24. Callout: drag a box and type 3 lines. White text sits 10 pt inside, the box grows to fit, and the tail stays. Undo is one step ("Add Callout").
25. Double-click an existing text and change it: undo restores the old text ("Edit Text"). Delete all the text and click away: it vanishes, and undo brings it back ("Delete Text").
26. **New:** double-click an existing text and click away without changing it. No "Edit Text" undo step is added.
27. While editing, ⌫, letters (t, r, v) and Enter edit the text only. ⌘A, ⌘X and ⌘V work in the text. **Changed:** ⌘C while editing now commits the text and copies the *image* (it no longer copies the selected text).
28. While editing, pick another color: the text recolors and keeps the new color after commit.
29. While editing, ⌘Z undoes the typing (see 56–60); ⌘+ / ⌘0 commit the text first, then zoom.
30. Crop (K): drag a rect. Outside is dimmed 50%. Enter applies it and the canvas shows the cropped area, fitted, with annotations in place.
31. ⌘Z undoes the crop, and ⇧⌘Z redoes it.
32. With a crop applied, press K: the full image shows with the crop outlined. A new rect plus Enter re-crops, and Esc leaves it unchanged.
33. With a crop, ⌘+/⌘−/⌘0 work and scroll within the crop. Resizing the window refits it. Drawing is limited to the crop.
34. Type text and close with the title-bar button, and again with File ▸ Close: the text is committed before the close (and now triggers the prompt in item 41).

**Copy, save, close (Task 11)**
35. ⌘C shows a "Copied" pill near the top of the canvas for about 1.2 s, then it fades. Pressing ⌘C repeatedly keeps it visible and restarts the timer. Clicks under the pill still reach the canvas.
36. The Copy button copies full size. Its menu's "Copy 1×" copies at 1×. ⌥⌘C also copies at 1×. Edit ▸ Copy / Copy 1× and File ▸ Save… work too.
37. Paste the ⌘C and ⌥⌘C results into a Jira Cloud ticket in the browser and into Slack. Both are sharp, and 1× shows at on-screen size. Also paste into Preview (File ▸ New from Clipboard) and check the size and DPI (144 for full on Retina, 72 for 1×).
38. If a crop is applied, the copy and the saved file contain only the cropped area, with the annotations.
39. ⌘S and the Save button open a save sheet in ~/Desktop named `Screenshot YYYY-MM-DD at HH.mm.ss.png`, PNG only. After saving, reopen the file with Open Image… and check it matches the editor (full resolution).
40. Saving to a read-only location (e.g. /System) shows an error alert.
41. Close (⌘W, the close button, File ▸ Close) with annotations not yet copied → a sheet appears with Copy & Close / Discard / Cancel. Cancel keeps the window open. Discard closes. Copy & Close closes and the clipboard holds the full-size image.
42. Close right after a copy or save → no prompt. Copy, then add or change an annotation, then close → prompt. Copy, double-click a text and commit it unchanged, then close → no prompt.
43. An image with no annotations (or all of them deleted) closes without a prompt.
44. After closing a capture editor, its temp PNG is gone from `$TMPDIR` (`ls $TMPDIR`). After closing an Open Image editor, the opened file is still there.
45. From the second install onward (after Screen Recording was granted to `black.markshot.Markshot` once, see Setup 3), rebuild and reinstall (`scripts/build-app.sh --install`): the permission is still granted. This requires an Apple Development identity.

**Quit (final fixes)**
46. With an editor holding uncopied annotations, ⌘Q (or menu bar → Quit) shows "Quit anyway?". Cancel keeps everything open; Quit exits.
47. After quitting with capture editors open, no `markshot-*.png` files remain in `$TMPDIR`.
48. Coloured text, step numbers (white on colour) and callout text (white) look the same in the editor and in the pasted image.

## v0.2

**Per-tool highlight colour, toolbar follows selection (Task 2)**
49. With nothing selected, pick H: the swatch shows yellow. Pick R: it shows the previous shared colour.
50. Select a blue arrow while red is current: the swatch shows blue, and deselecting shows red.
51. Draw a red arrow (it stays selected) and pick blue right away: the arrow turns blue, as in v0.1. Draw another arrow, press H and pick green: the arrow is deselected and stays as it was, the swatch shows green, and a new highlight is green. Switch to A: nothing is selected and the swatch shows the shared colour (unchanged). Switch back to H: the swatch shows green. Select an annotation and press V (Select): it stays selected.
52. Select an annotation and pick a colour or width: it restyles as one undo step (⌘Z restores it), as in v0.1.
53. With the Select tool, select a highlight and pick blue: the highlight turns blue. Deselect, then pick H: the swatch shows blue. Pick R: the shared colour is unchanged.

**Drag and typing robustness (Task 3)**
54. Drag a shape far past each edge of the image: at least 16 pt of it stays visible (all of it on an axis where it is smaller than 16 pt), and clicking that visible part still selects it. Repeat with a crop applied: it is held at the crop's edges. Repeat with a horizontal line: it stays fully inside vertically. Draw an arrow from bottom-left to top-right and drag it hard toward the bottom-right corner: part of the arrow itself (not just its bounding box) stays visible, and clicking that part selects it. Same with a large ellipse: part of its outline stays visible.
55. Hold the mouse mid-drag (moving, resizing, drawing, cropping) and press ⌘Z, then ⇧⌘Z: nothing happens, and on release the drag ends normally. With the mouse released, ⌘Z works again.
56. Type "abc" into a new text and press ⌘Z: the typing is undone and the editor stays open. ⇧⌘Z brings it back. Edit ▸ Undo / Redo while typing do the same and read "Undo Typing" / "Redo Typing".
57. While typing, press ⌘Z until nothing is left to undo, then press it again: nothing happens (the document is not undone, the editor stays open), and Edit ▸ Undo is disabled.
58. Type text, commit it (Esc or click outside), then ⌘Z: the whole text is removed in one step, and other annotations are untouched. Edit ▸ Undo reads "Undo Add Text".
59. Repeat 56–58 with an existing text (double-click to edit): ⌘Z while editing undoes only the typing. After commit, ⌘Z restores the previous text in one step ("Undo Edit Text").
60. While typing, ⌘C, ⌘S, ⌘W and ⌘+ still commit the text first. After committing and editing again, ⌘Z does not undo typing from the earlier edit.

**Standard Edit menu routing (Task 4)**
61. Press ⌘S. In the Save panel's name field, ⌘A selects the whole name, ⌘C then ⌘V pastes it at the caret, and ⌘X cuts it. Paste into another app (e.g. TextEdit): the clipboard holds the text, not the image. No "Copied" pill appears, and the image is not copied.
62. In the Save panel's name field, Edit ▸ Cut / Copy / Paste / Select All act on the field's text. Edit ▸ Copy 1× and File ▸ Save… are disabled while the panel is open. ⌘W, ⌘Z and ⌘+ do not reach the editor behind the panel, and View ▸ Zoom In / Zoom Out / Zoom to Fit are disabled. Cancel the panel: ⌘C on the canvas copies the image again.
63. With the canvas focused (click it), ⌘C and Edit ▸ Copy each copy the image at 2× and show the "Copied" pill. ⌥⌘C and Edit ▸ Copy 1× copy at 1×. Paste into Preview (File ▸ New from Clipboard) to check the size.
64. With the canvas focused, Edit ▸ Cut, Paste and Select All are disabled, and ⌘X / ⌘V / ⌘A do nothing harmful (no annotation is added or removed; at most a beep).
65. With the canvas focused, ⌘Z, ⇧⌘Z, ⌘W, ⌘+, ⌘−, ⌘0 and ⌘S still work as in v0.1, and Edit ▸ Undo / Redo still read "Undo <action>".
66. While typing in the inline text editor, ⌘C still commits the text and copies the image (pill shown), and ⌘X / ⌘V / ⌘A act on the typed text. Edit ▸ Copy from the menu while typing copies the selected text (standard text-field behaviour).
67. With the canvas focused, click a colour swatch, then press ⌘C: the image is still copied (pill shown). Clicking a swatch doesn't take focus, so ⌘C goes through the canvas.

**Crop polish (Task 5)**
68. Crop an image with no annotations, then ⌘W: the close prompt appears. Cancel, press ⌘C, then ⌘W: the window closes with no prompt. Crop again (no annotations) and press ⌘Q: "Quit anyway?" appears.
69. Apply a crop: the window shrinks to fit the crop (at most 85% of the screen), and its top-left corner stays put. ⌘Z: it grows back to fit the whole image. ⇧⌘Z: it shrinks again. Near the right or bottom edge of the screen, the grown window stays fully on screen.
70. Choose the crop tool and leave it (Esc or another tool) without applying: the window does not resize. Repeat with a crop applied: still no resize.
71. With a crop applied, choose the crop tool and click once (no drag) on the image: the crop outline stays. Press Enter: the crop is unchanged and ⌘Z has no new "Undo Crop" step.
72. With a crop applied, choose the crop tool, press ⌫: the outline disappears. Press Enter: the crop is removed (whole image shown, window refits) as one step; ⌘Z brings it back. Esc after ⌫ instead leaves the crop as it was.
73. Apply a crop, choose the crop tool, then ⌘Z: the outline shows the previous crop (or none). ⇧⌘Z: the outline follows again. Drag a new pending crop, then ⌘Z: the outline resets to the document's crop after that undo (which also undoes the last document change).
74. With a crop applied, select an annotation that extends past the crop: its dashed outline and handles stop at the crop's edge, and clicking where a hidden handle would be does not resize it.
75. With a crop applied, edit a text or callout that extends past the crop (double-click it, or type past the edge): the typed text is cut off at the crop's edge. While typing, use View ▸ Zoom In / Zoom Out from the menu, or resize the window: the text field and its clipping follow. (⌘+ / ⌘− commit the text first, then zoom.) Clicking outside the text field still commits the edit.

## v0.3

**Rendering fidelity (Task 1)**
76. On a Retina display, draw a rect, an arrow and some text, then compare the canvas at 100% with a 1× copy (⌥⌘C) pasted into Preview (File ▸ New from Clipboard) at the same size: the shadows have the same offset (about 1 pt down) and softness. Repeat on a non-Retina display if one is available, and after dragging the window between displays: the on-screen shadow stays the same.
77. Capture a small area (so the editor opens at actual size, 100%) containing sharp UI text: the image looks crisp, with sharp pixel edges. Press ⌘+ once (125%): the image looks smooth, not blocky. Press ⌘− twice (80%): still smooth. Press ⌘+ once (100% again): crisp. (Zoom steps are ×1.25, so 200% is not reachable from the menu; nearest-neighbour is used only at whole device-pixel ratios.)
78. Pixelate a region of small UI text (e.g. a menu or a paragraph of 11–13 pt text): the text is unreadable, and the blocks are visibly larger than in v0.2 (14 pt). The exported PNG shows the same blocks.

**Text halo and shape clamping (Task 2)**
79. Type text over a busy or dark part of the image with the text tool: while typing, the white halo is a crisp outline about 2 pt wide hugging each glyph (not a soft glow), and it lines up exactly with the letters. Press Esc to commit: the halo does not visibly change (no jump in width or softness, no shift). Repeat at ⌘+ and ⌘− zoom, and on a Retina and a non-Retina display if available. Edit a callout: its white text has no halo. The halo is not clipped at the left or top edge of the first letter.
80. With the rect tool, start near the bottom-right corner of the image (closer to the right edge than to the bottom) and Shift-drag well past both edges: the shape stays a square, shrinking to fit the nearer edge. Repeat towards the top-left corner and with the ellipse tool: it stays a circle.
81. With the callout tool, click (don't drag) near the bottom-right corner of the image: the box appears fully inside the image, and its tail points up from above the box. Click near the top-left: the box appears at the click with its tail below, as before.

**App robustness (Task 3)**
82. Capture something so an editor is open, then kill MarkShot from Terminal with `kill -9 $(pgrep -f /Applications/MarkShot.app)`. Note the capture in `ls $TMPDIR/markshot-*.png`. Relaunch MarkShot: `ls $TMPDIR/markshot-*.png` now finds nothing.
83. Open Image… on a corrupt file (e.g. `echo junk > /tmp/bad.png`): the alert title is "Couldn’t open the image". A failed capture still says "Couldn’t capture the screen".
84. Start dragging a new rectangle and, without releasing the mouse, ⌘-Tab to another app; release there, then come back: no half-drawn shape is left, nothing was added, and ⌘Z undoes the previous step as usual (not blocked). Repeat while moving and resizing an existing annotation (it is back where it started) and while dragging a crop (the pending crop is unchanged).
85. Click a colour swatch in the toolbar, then press ⌘=: the canvas zooms in. Repeat after clicking a tool, a width and Copy, and with Full Keyboard Access turned on (System Settings ▸ Keyboard ▸ Keyboard navigation). While typing in a text annotation, click a swatch: the text recolours and you can keep typing without clicking back into it.
86. Add and move several annotations at a fixed zoom (⌘+): the window doesn't resize or jump. Apply a crop, then undo and redo it: the window still refits to the crop each time, and choosing or leaving the crop tool still shows the whole image or the crop.

**Core rules (Task 4)**
87. Crop an image with no annotations, press ⌘C, then remove the crop (crop tool, ⌫, Enter) and press ⌘W: the close prompt appears. Cancel, press ⌘Z (the crop is back, as copied), then ⌘W: the window closes with no prompt. Without copying, crop and then remove the crop, then ⌘W: no prompt (as in v0.2). *(v0.4: the first two sentences are superseded by item 96, which expects no prompt there; the third still holds.)*
88. Apply a tight crop that leaves only a few points of a line or arrow showing at the crop's edge. Drag it mostly along the edge with a slight outward drift: it follows the drag along the edge instead of snapping back to where it started, and never shows less of itself than when the drag began. Drag it back in: it moves freely.
89. Switch to the Select tool (V), click a highlight to select it, and pick a colour: the highlight recolours. Press A and draw an arrow: it keeps the arrow's own colour (switching to A clears the selection). Press H and draw a highlight: it uses the colour just picked. Also: with H current, draw a highlight (it stays selected) and pick a colour: it recolours and the next highlight uses that colour. With nothing selected, a colour pick goes to the current tool.
90. Every editor shortcut still works with the canvas focused: ⌘+ (with or without Shift), ⌘=, ⌘−, ⌘0, ⌘W, ⌘C, ⌥⌘C (1× copy, not a full copy), ⌘S, ⌘Z, ⇧⌘Z (redo, not undo). While typing in a text annotation: ⌘X, ⌘V, ⌘A, ⌘Z and ⇧⌘Z act on the text. With Caps Lock on, ⌘Z still undoes and ⌘C still copies.

**Cleanup (Task 5)**
91. Open the File, Edit and View menus with an editor open: they show Open Image… ⌘O, Close ⌘W, Save… ⌘S; Undo ⌘Z, Redo ⇧⌘Z, Cut ⌘X, Copy ⌘C, Copy 1× ⌥⌘C, Paste ⌘V, Delete (no shortcut), Select All ⌘A; Zoom In ⌘+, Zoom Out ⌘−, Zoom to Fit ⌘0. Zoom In appears once (no separate ⌘= item). Choose each File, Edit and View item from the menu with the canvas focused, and press each shown shortcut: each does what its label says (Cut, Paste and Select All are disabled on the canvas). ⌘= still zooms in, though the menu doesn't show it.
92. In the Save panel's name field, ⌘A, ⌘X, ⌘V and ⌘C act on the file name (not the image), and File ▸ Save…, Edit ▸ Copy 1× and the View zoom items are disabled while the panel is open. While typing in a text annotation, Edit ▸ Undo and ⌘Z undo the typing, not the document.

## v0.4

**Unsaved rule and capture cleanup (Task 1)**
93. Annotate, ⌘C, ⌘Z, ⇧⌘Z, then ⌘W: no prompt.
94. Crop, ⌘C, ⌘Z back to the untouched capture, then ⌘W: no prompt.
95. Annotate, ⌘C, add one more arrow, then ⌘W: a prompt.
96. Rule change from item 87: crop an image with no annotations, ⌘C, then remove the crop (crop tool, ⌫, Enter) and ⌘W: no prompt now, because the untouched image has nothing to lose. With an annotation as well, the same steps do prompt; Cancel, ⌘Z (the crop is back, as copied), then ⌘W: no prompt.
97. Open Image… on a corrupt file named like a capture outside the temp folder (e.g. `echo junk > ~/Desktop/markshot-junk.png`): the alert says "Couldn’t open the image", and the file is still on the Desktop afterwards. Delete it by hand. (A capture whose file fails to load is deleted at once; that path cannot be triggered by hand and is covered by `TempCapturesTests.deleteOnlyCaptures` and `CaptureLoaderTests.unreadableCaptureIsDeleted`.)

**Callout tail placement (Task 2)**
98. Crop to a short, wide strip about 80 pt tall (between 60 and 100), then click the callout tool within its top 30 pt: the callout's tail points sideways (right, or left near the right edge), not below, instead of vanishing, and the tail stays inside the crop. In a crop too small for the box and any tail, the callout shows no tail: for example, a crop about 150×80 pt.

**Open Image routing, modifiers and halo (Task 3)**
99. With no editor open, choose Open Image… from the menu bar extra: the Open panel appears. Pick an image; with its editor focused (canvas has focus), choose File ▸ Open Image…, then cancel and press ⌘O: the Open panel appears both times. Also while typing in a text annotation, ⌘O opens the panel.
100. With an editor open, minimise it with the window's yellow button so MarkShot stays the active app (its menu bar still shows) but no editor window is key: File ▸ Open Image… is enabled and opens the panel, and so does ⌘O.
101. With Caps Lock on, ⌘O, ⌘Z and ⌘C still work with the canvas focused, and the File, Edit and View menus still show the same shortcuts as item 91.
102. Add a text annotation and type Japanese with an input method (e.g. Japanese – Romaji, type "nihongo" before confirming): the marked (uncommitted) text shows a single underline, not a doubled or thicker one, and the white halo still surrounds the glyphs. Confirm with Return: the underline goes away and the text keeps its halo.

## v0.5

**Last minors (Task 1)**
103. Code-review-only: a clipboard failure can't be forced by hand. In `EditorWindowController.copyImage`, a failed `Exporter.copy` shows a sheet "Couldn’t copy the image" ("Try again.") and returns false, so Copy & Close in the close prompt leaves the window open with that sheet showing.

## Capture sound

104. Each capture (region, window, full screen, and Ctrl-Shift-4) plays the macOS shutter sound when the picture is taken. Pressing Esc to cancel plays no sound. With "Play user interface sound effects" turned off in System Settings > Sound, no sound plays.

## v0.6

**Settings, shortcuts, launch at login, menu bar icon (Task 4)**
105. Fresh install (no MarkShot settings saved: `defaults delete black.markshot.Markshot` first): ⌃⇧4 still starts a region capture, exactly as in v0.5. Settings shows Capture Region ⌃⇧4 and "Record Shortcut" for Window and Full Screen; the menu bar icon is shown.
106. Recording: click the Capture Window field: it shows "Type shortcut…". Press ⌃⌥W: the field shows ⌃⌥W and the shortcut starts a window capture. Click it again and press Esc: recording stops and ⌃⌥W is kept. Click it and press ⌫: the field shows "Record Shortcut" and ⌃⌥W does nothing. The × button clears a shortcut the same way. Clicking another field, closing the window, or switching to another app while recording also stops recording, and the shortcuts work again afterwards.
107. Refused shortcuts: while recording, press ⇧W: "Use at least one of ⌘, ⌃ or ⌥." shows and recording continues. Press ⌃⇧4 in the Window field while Region has it: "Already used by Capture Region." shows. ⌘-chords (e.g. ⌥⌘W, even ⌘W and ⌘Q) are recorded rather than closing the window or quitting.
108. Click **Use macOS Screenshot Keys (⇧⌘4, ⇧⌘3)** with the macOS screenshot shortcuts still on: Region shows ⇧⌘4 and Full Screen ⇧⌘3, each with a warning naming the macOS shortcut and an **Open Keyboard Settings…** button, which opens System Settings → Keyboard. A Window shortcut that was ⇧⌘4 or ⇧⌘3 is cleared.
109. In System Settings → Keyboard → Keyboard Shortcuts → Screenshots, untick "Save picture of selected area as a file" and "Save picture of screen as a file", then click back into the MarkShot Settings window: both warnings disappear. ⇧⌘4 now starts a MarkShot region capture and ⇧⌘3 a full-screen one (not the macOS screenshot). Turn the macOS ones back on and re-focus the window: the warnings return.
110. With Region at ⌃⇧4, click its field and press ⌃⇧4 (e.g. to record it for another action): no capture starts while recording.
111. Best effort (may not be reproducible by hand: Carbon `RegisterEventHotKey` usually succeeds even when another app registered the same chord, and only one of them then gets it): if registering a shortcut does fail, the field shows it with "Couldn’t register this shortcut. Another app may be using it." If no app on hand makes registration fail, skip this item.
112. Turn **Launch at login** on: System Settings → General → Login Items lists MarkShot (if macOS asks for approval, the note "Allow MarkShot in System Settings → General → Login Items." and **Open Login Items…** show, and the button opens that pane). Log out and in: MarkShot starts and its shortcuts work. Turn it off: it is gone from Login Items and doesn't start at the next login. If turning it on or off fails, an alert "Couldn’t change Launch at login" shows the error and the switch shows the real state.
113. Turn **Show icon in menu bar** off: the icon disappears and the note "To open Settings again, open MarkShot from Applications or Spotlight." shows. Close Settings, then open MarkShot again from Applications (it is still running): Settings opens. Turn the icon back on there: it reappears.
114. With the icon hidden, quit MarkShot (⌘Q in Settings) and launch it by hand: Settings opens. With the icon hidden and Launch at login on, log out and in: MarkShot starts with no window, and its shortcuts work.
115. Settings… ⌘, from the menu bar menu opens Settings; with an editor focused, MarkShot ▸ Settings… (listed above Quit MarkShot) and ⌘, open it too. Only one Settings window ever exists; it is centred the first time, titled "MarkShot Settings", and can't be resized.
116. Activation: with an editor open, open Settings then close it: MarkShot keeps its Dock icon and menu bar while the editor is open. With Settings open, close the last editor: Settings stays usable (focusable, ⌘W closes it). With neither open, the Dock icon goes away.
    - With an editor open, click the Dock icon: the editor comes forward and Settings does not open.
117. Change shortcuts, the icon setting and Launch at login, quit and relaunch: all are kept.

## v0.7

**Auto-save on close and quit (Task 2)**
118. Setting off (default): closing and quitting behave exactly as in v0.6 (close sheet Copy & Close / Discard / Cancel; quit prompt), and no file is written.
119. Turn **Save screenshots when closing the editor** on. The caption reads "Saved to Desktop as “Screenshot <date> at <time>.png”." (or your macOS screenshot folder). Capture a region, wait a few seconds, close it without editing: no prompt, and a file named with the capture time (not the close time) appears on the Desktop.
120. Capture, copy (⌘C), then close: the capture is still saved as a file.
121. Open Image… an image and close it unedited: no file is written. Open it again, add an arrow and close: a new `Screenshot … .png` is written with the closing time; the original file is unchanged.
122. Capture, ⌘S to save it somewhere, then close without further changes: only the ⌘S file exists, no second file. Edit after ⌘S, then close: the edited version is auto-saved.
123. Name clash: create a file with the name the next save will take (or capture twice within the same second and close both): the second file gets ` (2)` before `.png`; nothing is overwritten.
124. Custom location: in ⇧⌘5 → Options choose another folder (e.g. Documents). Come back to MarkShot Settings: the caption names that folder. Capture and close: the file is saved there. A location that no longer exists falls back to the Desktop.
125. Read-only folder: set the macOS screenshot location to a folder you can't write to (e.g. `defaults write com.apple.screencapture location /System`, then put it back afterwards). Capture and close: a sheet "Couldn’t save the screenshot" shows the reason and the folder, and the window stays open.
126. Quit with 2 editors open (capture twice), setting on: no prompt, MarkShot quits, and 2 files are written.
127. Quit with a failing save (read-only folder as in 125) and 2 editors: an alert "Couldn’t save 2 screenshots" shows the first reason; MarkShot keeps running and both editors stay open. With one opened, unedited image and one capture, only the capture's failure is counted: the unedited opened image's editor closes; the capture stays open; the alert says 1.

**Share button (Task 3)**
128. Capture a region and click **Share** in the toolbar: the macOS share picker opens under the button and lists AirDrop, Messages, Mail, Notes… (depending on your setup).
129. Add an arrow and a crop, then share to Notes or Mail: the attachment is named like the screenshot ("Screenshot <date> at <time>.png") and shows the annotations and the crop.
130. With **Save screenshots when closing the editor** off: share to a service, then close the editor: no close prompt. Open another capture, open the picker and cancel it (Esc), then close: the prompt still appears.
131. Share with an open text edit: the typed text is in the shared image.
132. Share a few times, quit and relaunch MarkShot: no `markshot-share-*` folders remain in the temp folder (`ls $TMPDIR`).
133. First auto-save shows the macOS access prompt ("MarkShot would like to access files in your Desktop folder"). Choose Don't Allow: the failure sheet mentions Privacy & Security → Files and Folders and the window stays open. Allow MarkShot there in System Settings: the next close saves.

## v0.8

**Floating thumbnail (Task 2)**
134. Setting on (default). Type in TextEdit, then capture a region with the shortcut: a thumbnail slides in at the bottom-right, and you can keep typing in TextEdit without clicking (focus is not stolen). MarkShot gets no Dock icon.
135. Click the thumbnail: it goes away and the editor opens for that capture, in front and focused. Close it with auto-save on: the file name has the capture time, not the click time.
136. Timer, auto-save off: capture and wait 5 seconds: the thumbnail goes away and no file is written; `ls $TMPDIR` shows no `markshot-*.png` left for it. Settings caption reads "If you ignore it, it’s discarded. Turn on ‘Save screenshots when closing the editor’ to keep it."
137. Timer, auto-save on: capture and wait: the thumbnail goes away and `Screenshot <capture time>.png` appears in the screenshot folder. Settings caption reads "If you ignore it, it’s saved to <folder>." and changes as soon as you flip the auto-save toggle.
138. Hover: keep the mouse over the thumbnail for 10 seconds: it stays and an × shows at its top-left. Move away: it goes away 5 seconds later.
139. Click the ×: it goes away at once, saved or discarded per the setting.
140. Swipe right more than ~60 pt: it flicks away (saved or discarded per the setting). Swipe right a little and let go: it springs back and stays.
141. Capture three times quickly: three thumbnails stack upward, newest at the bottom, 8 pt apart. Dismiss the middle one: the top one moves down. On a small screen, keep capturing until the stack is full: the oldest goes away (saved or discarded per the setting).
142. Turn **Show floating thumbnail after a capture** off: each capture opens the editor straight away, exactly as in v0.7.
143. Read-only folder (as in 125), auto-save on: capture and let the thumbnail time out: the editor opens for that capture with the sheet "Couldn’t save the screenshot" showing the reason and folder, ending "Save it elsewhere with ⌘S, or choose another screenshot folder in ⇧⌘5 → Options."
144. Quit with two thumbnails showing, auto-save on: MarkShot quits and both are saved. With auto-save off: MarkShot quits and nothing is written; no `markshot-*.png` remain in `$TMPDIR`.
145. Quit with a thumbnail showing and a read-only folder (auto-save on): MarkShot doesn't quit; the capture opens in the editor with the failure sheet.
146. Second display: move the mouse to it and capture there: the thumbnail appears at the bottom-right of that display. Unplug that display while a thumbnail shows: it moves to the main screen.
147. Over a full-screen app (e.g. Safari in full screen) and on another Space: capture: the thumbnail shows over it, and switching Spaces keeps it visible.
148. Auto-save off, one thumbnail showing and one editor with an arrow added: Quit → the "Quit anyway?" prompt shows and the thumbnail stays (its timer is paused while the prompt is up). Cancel: the thumbnail is still there and goes away 5 seconds later. Quit again → Quit: MarkShot quits and no `markshot-*.png` remain in `$TMPDIR`.
149. Hover sync: rest the mouse where the next thumbnail will appear and capture with the shortcut without moving the mouse: once it has slid in under the pointer, the × shows and it doesn't time out; move away: it goes away 5 seconds later. With three stacked, rest the pointer on the middle one and dismiss the bottom one with a swipe: the one that moves under the pointer pauses; the one that moved away times out.
150. Drag the thumbnail (up or left) into a Finder window: `Screenshot <capture time>.png` is created there and opens as the capture; the thumbnail is hidden during the drag and gone after the drop (saved to the screenshot folder too with auto-save on, discarded with it off).
151. Drag the thumbnail into a Slack message and into a browser upload field (e.g. a Jira attachment drop zone): the PNG is attached/uploaded and the thumbnail goes away. The file it dropped stays readable after the drop (in `$TMPDIR/markshot-share-*`, removed at the next launch).
152. Start dragging the thumbnail and press Esc (or drop it on the menu bar, which refuses the drop): the drag image slides back, the thumbnail shows again in its place, and it times out 5 seconds later.
153. Right-click the thumbnail (and Control-click it): the menu shows Open in Editor, Copy, Save…, Share…, Delete; while it is open the thumbnail doesn't time out, even after 10 seconds. Close the menu with Esc: it times out 5 seconds later. Open in Editor: the editor opens for that capture, as with a click.
154. Menu → Copy: paste into Preview (File → New from Clipboard): the full-resolution capture; the thumbnail went away (saved or discarded per the setting).
155. Menu → Save…: a save panel opens at the screenshot folder named `Screenshot <capture time>.png`; the thumbnail doesn't time out behind it, even after 10 seconds. Save: the file is written there, the thumbnail goes away and focus returns to the app you were in; with auto-save on, no second copy is written to the screenshot folder. Again with Cancel: the thumbnail stays, times out 5 seconds later, and focus returns to the app you were in. Save into a read-only folder: an error alert, and the thumbnail stays.
156. Menu → Share…: the share picker opens at the thumbnail; it doesn't time out while the picker is open. Choose Notes (or AirDrop): the image is shared and the thumbnail goes away (saved or discarded per the setting). Again, choose Mail (or AirDrop) and cancel its own sheet: the thumbnail stays and times out 5 seconds later, and focus returns to the app you were in. Again and close the picker without a choice: it stays and times out 5 seconds later, and focus returns to the app you were in. Again, and while the picker is open click into another app: that app keeps focus, and the thumbnail stays and times out 5 seconds later.
157. Menu → Delete, with auto-save on: the thumbnail goes away and nothing is written to the screenshot folder; no `markshot-*.png` for it remains in `$TMPDIR`.
158. Editor Share button (regression after the share-file refactor): the picker still offers the annotated PNG named after the capture time.

## ⌘Q closes windows

159. Open two editors (one with an annotation) and Settings, then press ⌘Q in an editor: Settings closes, the clean editor closes, the edited one shows its unsaved-changes sheet (or, with auto-save on, saves and closes). MarkShot stays in the menu bar and the global capture shortcut still works.
160. In that sheet choose Cancel: that editor stays open; the others are closed. Press ⌘Q again and choose Discard: it closes.
161. With only Settings open, ⌘Q closes Settings and MarkShot stays running. While a shortcut recorder is listening, ⌘Q is recorded as a shortcut instead of closing.
162. ⌥⌘Q in an editor (and MarkShot → Quit MarkShot) quits the app, with the same save/prompt handling as the menu bar Quit. The **Quit MarkShot** button in Settings quits too.
163. Log out (or restart) with an edited editor open: macOS's quit still goes through the usual prompt or auto-save, as before.

## v0.9

164. Open the editor and press P: the Pen button in the toolbar is selected (pencil tip icon, tooltip "Pen (P)") and the cursor over the image is a crosshair.
165. With the pen, drag a slow scribble, then a fast one: the stroke follows the mouse smoothly while you drag, and the stroke you get on release looks the same as the preview (no jump, no visible corners).
166. Click once with the pen without moving: a dot appears in the current colour and width, selected.
167. Pick another colour and width with the pen active, then draw: the new stroke uses them. Switch to Arrow, Rectangle and Text: Text uses that same colour (it ignores width), and Arrow and Rectangle use the same colour and width (all tools except the highlighter share one style). Switch to Highlight: it keeps its own colour (yellow by default) and width.
168. Start a stroke inside the image and drag it past the edge of the image (and, with a crop applied, past the crop edge): the stroke stays inside the visible area and follows the edge. Starting a stroke outside the image draws nothing.
169. Select tool: click right on a stroke: it is selected, with a dashed outline around its bounds and no resize handles. Click inside the outline but away from the ink (e.g. in the hollow of a big loop): nothing is selected.
170. Drag a selected stroke: it moves with the mouse, and moving it always leaves part of its ink visible (it can't be pushed off the image, even a diagonal or L-shaped stroke dragged toward a corner). Press ⌫: it is deleted.
171. With a stroke selected, pick another colour and another width: it changes, as one undo step each. Double-click a stroke in Select: nothing special happens (no text editor).
172. ⌘Z after drawing a long scribble removes the whole stroke in one step (menu shows "Undo Add Pen"); ⇧⌘Z brings it back. The same for moving, recolouring and deleting a stroke.
173. Draw strokes over a busy part of a screenshot, then Copy, Save, Share and close with auto-save on (and open the capture from the floating thumbnail): the strokes appear with their soft shadow in each result, matching the editor.
174. Hold the mouse down and scribble for 10 seconds or more: the editor stays responsive, the stroke keeps following the mouse, and the result is still smooth.

## v0.10

175. Capture a region: the editor toolbar ends with a trash button (tooltip "Delete screenshot (⌘⌫)"), and File shows **Delete Screenshot ⌘⌫** after Close. Open an image with Open Image…: no trash button, and File ▸ Delete Screenshot is greyed out; ⌘⌫ on its canvas does nothing.
176. With auto-save off, draw an arrow on a capture and click the trash button: the editor closes at once with no sheet. Nothing is written to the screenshot folder and no `markshot-*.png` for it remains in `$TMPDIR`.
177. With auto-save on, capture, annotate and press ⌘⌫: the editor closes without asking and nothing is written to the screenshot folder. Close another capture with ⌘W: it is still auto-saved as before.
178. Add a text annotation and, while typing, press ⌘⌫: the text before the cursor on that line is deleted and the editor stays open. Click away to finish the text, then ⌘⌫ deletes the screenshot.
179. Press ⌘S on a capture and, with the Save panel open, press ⌘⌫ in its name field: it edits the name (the screenshot isn't deleted), and File ▸ Delete Screenshot is greyed out while the panel is open. The trash button does nothing while the panel is open.
180. Press ⌘⌫ during a pen or arrow drag (mouse still down): the editor closes cleanly, with no stray shape or error.
181. Exact time: start a Region capture with a clock showing seconds on screen, drag slowly for a few seconds and release on a known second. With auto-save on, close the editor: the file name's time is the second you released (or at most one second later, if the shot fell at the end of a second), not the time you closed the editor. The same for Window (the click) and Full Screen.
182. With the floating thumbnail on, capture and let it time out with auto-save on, and drag another one into Finder: both names carry the moment of the shot (not 5 seconds later, not the drop time).
183. Editor ⌘S on a capture: the Save panel proposes `Screenshot <capture time>.png` even if you wait a minute before pressing ⌘S. On an opened image it proposes the current time.
184. Editor Share and thumbnail Share…/Save…: the file is named for the moment of the shot.
185. Two captures within the same second (e.g. Full Screen twice quickly) with auto-save on: the second file gets ` (2)`; nothing is overwritten.

## v0.11

186. Open the editor: after the six colour swatches there is a rainbow ring (tooltip "Custom Colour…"). On first use it is empty inside.
187. With nothing selected and the Arrow tool, click the rainbow swatch: the macOS colour panel opens just under the rainbow swatch, centred on it, with no opacity slider. Pick a colour on the wheel: when you release, the rainbow swatch fills with it and is selected (no preset swatch is), and the next arrow you draw uses it. Rectangle, Text and Pen use it too; Highlight keeps its own colour.
188. Select an existing shape, then pick a colour in the panel: the shape changes on release. Dragging around the wheel and releasing once is one ⌘Z step ("Undo Change Color"), not many.
189. In the panel's sliders view, set the profile pop-up to sRGB and type a hex value (e.g. 7A3EF0): the selected shape takes exactly that colour. Type FF3B30: the Red preset swatch shows selected. Copy it and paste into Preview, and save with ⌘S: the pixels match the editor (check with Digital Color Meter, set to sRGB).
190. Use the panel's eyedropper on a colour in the screenshot: the selected shape takes that colour.
191. Click a preset swatch (e.g. Blue): the shape turns blue and the preset is selected; the rainbow swatch still shows the last custom colour. Click the rainbow swatch again: the shape goes back to that custom colour, as one undo step.
192. While typing in a text annotation, pick a colour in the panel: the whole text changes colour, the edit stays open, and you can keep typing after clicking back into the text.
193. Open two editors, open the panel from the first, then click into the second and pick a colour: it applies to the second only.
194. Close the editor the panel works for: the panel closes too. Quit and relaunch MarkShot: the rainbow swatch still shows the last custom colour.
195. Pick a colour from the panel's Display P3 or a very saturated "Crayons"/catalogue colour: the shape gets the nearest sRGB colour, with no error.
196. Press ⌘S to open the Save panel, then pick a colour in the colour panel (or use its eyedropper): nothing changes behind the sheet and no undo step is added. Cancel the Save panel: picks apply again.
197. A highlighter in a custom colour still multiplies over the image with the same transparency; a callout in a custom colour has white text.

## v0.11.1

198. Move the editor so its toolbar is near the bottom of the screen and click the rainbow swatch: the colour panel opens just above the swatch instead, fully on screen. With the editor at the left or right screen edge, the panel is pushed inside the screen. On a second display, it opens on that display.
199. With the panel open, drag it elsewhere and click the rainbow swatch again: it stays where you put it. Close the panel (or the editor) and click the swatch again: it opens under the swatch again, not where it was last.

## v0.12

200. Draw a callout and a step in each preset colour: yellow ones have dark text/numbers; red, orange, green, blue and black keep white. While typing in a yellow callout the text is dark too, and matches after you finish.
201. Pick a very light custom colour (e.g. #F0F0F0) for a callout and a step: dark text; a dark custom colour (#303030): white. Changing a selected callout from blue to yellow flips its text colour, and ⌘Z flips it back.
202. Copy, Save, Share and auto-save a yellow callout and step: the exported image shows the same dark text as the editor.
203. With two displays, give Capture Full Screen a shortcut, put the mouse on the secondary display and press it: the capture is of the secondary display, at its full resolution, and the thumbnail appears there. With the mouse on the main display: the main display. (Choosing it from the menu bar menu captures the display whose menu bar you clicked.) Also with the pointer resting on the very bottom edge of the secondary display. With one display: unchanged. If a display is mirrored, Full Screen with the mouse on the extended one captures that one.
204. Rearrange the displays in System Settings (make the other one main), then repeat 203: still the display under the mouse.
205. Settings: under "Save screenshots when closing the editor" there is **Save to: macOS Screenshot Folder (<name>)**; in its menu the folder in use has a checkmark. Choose… opens a folder picker as a sheet (New Folder works); pick a folder: the menu shows it, and both captions name it.
206. With auto-save on and a chosen folder, close an editor and let a thumbnail time out: both files land in the chosen folder, not the macOS one. ⇧⌘5 → Options still shows the macOS folder unchanged.
207. Editor ⌘S and thumbnail Save…: the save panel opens at the chosen folder.
208. Choose a folder on a USB drive, eject it, come back to Settings: a warning says it isn't available and saving goes to the macOS folder; auto-save writes there. Plug it back in and return to Settings: the warning is gone.
209. Save to → macOS Screenshot Folder: saving goes back to the macOS folder; quit and relaunch: the choice is kept either way.
210. Choose a folder MarkShot may not write to (e.g. a read-only one): auto-save fails with the usual sheet naming that folder. Choose a folder inside Documents and deny the Files and Folders prompt: Settings does not call it unavailable, and auto-save fails with the sheet that points to Privacy & Security → Files and Folders.

## v0.12.1

211. Draw about 10 big scribbles with the pen across a full-screen Retina capture, then draw another one, and drag a rectangle and an arrow: the new shape follows the mouse smoothly (no visible lag), unlike before.
212. Move and resize a shape that sits under other shapes (e.g. a rectangle drawn first, under a highlight and an arrow): while dragging it stays under them, exactly as after you let go; its shadow looks the same during and after the drag.
213. Drag with the zoom at Fit, at 100% and at 200% (scrolled), and on a non-Retina display: no blur, shift or colour change of the rest of the image when the drag starts or ends. On a Display P3 screenshot the colours don't change while dragging.
214. Draw and move a pixelate region, and drag the crop tool over a busy image: everything still looks right (pixelate drags keep the old full redraw).
215. Start a drag and press ⌘+ (or scroll with the trackpad) while holding the mouse: the view updates correctly; release: the shape lands where shown.
