# MarkShot — backlog

Every item listed in the v0.2 backlog shipped in v0.2 or v0.3, except the permission alert below, which was closed with no change.

- Closed as working as intended: the "Open System Settings" permission alert appears only from the second failed capture, because the first attempt shows the system's own permission prompt and showing both at once would stack two dialogs.

## Open minors

Small issues found in v0.3 review and left for later. None of them loses work.

- The canvas reads the display's backing scale from two places; they agree today but could drift.
- The shadow constants are repeated in the shape layer-clipping code instead of shared with the renderer.
- The ink-bounds calculation has a case that can never be reached.
- The backing-scale-2 shadow test is only a smoke test and isn't labelled as one.
- On a very small image the callout's tail can be clamped onto the box edge, so no tail is drawn.
- A callout created by a click is kept inside the image, not inside the crop.
- The text halo's stroke-only drawing mode is reset by hand rather than with `defer`.
- The underline of marked (IME) text is drawn twice while typing.
- If a capture can't be loaded, its temp file stays until the next launch instead of being deleted at once.
- The temp-capture cleanup has no test for symlinks or for the capture-load-failure path, and one of its options (`.skipsSubdirectoryDescendants`) suggests a recursion it never does.
- The conversion from key-event modifier flags to shortcut modifiers has no test.
- Undoing or redoing back to the state that was last copied or saved can still count as unsaved, so closing may prompt when nothing would be lost (safe, but cautious).
