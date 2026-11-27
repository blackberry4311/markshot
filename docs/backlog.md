# MarkShot — backlog

Every item listed in the v0.2 backlog shipped in v0.2 or v0.3, except the permission alert below, which was closed with no change. Every minor left open after v0.3 was closed in v0.4.

- Closed as working as intended: the "Open System Settings" permission alert appears only from the second failed capture, because the first attempt shows the system's own permission prompt and showing both at once would stack two dialogs.
- Superseded: the v0.3 notes about the cautious close prompt (undoing or redoing back to the last copied or saved state could still prompt) and about undoing an exported crop no longer apply. Since v0.4 the close prompt compares content (annotations and crop) with what was last copied or saved, not the undo history.

## Open minors

Small issues found in v0.4 review and left for later. None of them loses work.

- If writing to the clipboard fails, Copy & Close in the close prompt leaves the window open with no error message. A clipboard failure is practically unreachable.
- The tests for recognising a capture's temp file only use paths that don't exist on disk, so they never check a real file or a symlinked temp folder.
- Which annotation kinds get a drop shadow is decided separately in the renderer's drawing and in its ink-bounds measurement; one shared "is shadowed" check would keep the two in step.
- Deleting a capture whose file fails to load is checked only by the file-check unit test (`TempCapturesTests.deleteOnlyCaptures`), not end-to-end.
