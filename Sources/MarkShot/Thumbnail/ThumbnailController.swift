import AppKit
import MarkShotCore
import UniformTypeIdentifiers

/// How a thumbnail goes away.
enum ThumbnailResolution {
    /// Open the editor for the capture; the editor owns the temporary file from then on.
    case openEditor
    /// The dismissal rule (`ThumbnailDismissal`): saved to the screenshot folder when auto-save is on, else
    /// discarded. A failed save opens the editor with the error instead.
    case dismiss
    /// Discarded without saving (the temporary file is deleted). Also used after Save… wrote the image, so it
    /// isn't auto-saved a second time.
    case discard
}

/// The floating thumbnails shown after a capture: one panel each, stacked up from the bottom-right corner of
/// the screen they were captured on, newest in the corner. Each lives for `lifetime` seconds (paused while the
/// mouse is over it, and while its menu, a Save panel, share picker or alert for it, or its drag is in progress)
/// and is resolved exactly once: click or Open in Editor → editor; timer, ×, swipe, overflow, quit, a drop,
/// Copy or a share → the dismissal rule; Save… or Delete → no further save.
@MainActor
final class ThumbnailController {
    static let shared = ThumbnailController()

    static let lifetime: TimeInterval = 5
    private static let margin: CGFloat = 16
    private static let spacing: CGFloat = 8
    private static let moveDuration: TimeInterval = 0.25

    /// Showing thumbnails, oldest first, across all screens.
    private var thumbnails: [Thumbnail] = []
    /// Open share pickers (each held by its delegate) until they report a choice or none.
    private var shareSessions: [ThumbnailShareDelegate] = []
    /// While true (the quit prompt is up), no timer runs.
    private var timersPaused = false

    private init() {
        // A display was added, removed or rearranged, or the Dock moved: re-stack (a thumbnail whose screen is
        // gone moves to the main screen).
        NotificationCenter.default.addObserver(forName: NSApplication.didChangeScreenParametersNotification,
                                               object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.layout() }
        }
    }

    var isEmpty: Bool { thumbnails.isEmpty }

    /// Shows a thumbnail for a capture whose temporary file is `captureURL`, sliding in at the bottom-right of
    /// `screen` (else the main screen). From now on the thumbnail owns the file until it is resolved.
    func show(image: CGImage, scale: CGFloat, captureURL: URL, capturedAt: Date, screen: NSScreen?) {
        guard let screen = screen ?? NSScreen.main else {
            // No screen to show it on: behave as with the setting off.
            AppCoordinator.shared.openEditor(image: image, scale: scale, title: nil, captureURL: captureURL,
                                             createdAt: capturedAt)
            return
        }
        let pointSize = CGSize(width: CGFloat(image.width) / scale, height: CGFloat(image.height) / scale)
        let thumbnail = Thumbnail(image: image, scale: scale, captureURL: captureURL, capturedAt: capturedAt,
                                  displayID: screen.displayID, size: ThumbnailLayout.size(forImage: pointSize))
        wire(thumbnail)
        thumbnails.append(thumbnail)
        layout(entering: thumbnail)
        restartTimerIfIdle(thumbnail)
    }

    /// Resolves `thumbnail` once (later calls do nothing), removes its panel and re-stacks the rest.
    func resolve(_ thumbnail: Thumbnail, _ resolution: ThumbnailResolution, exit: Exit = .fade) {
        guard finish(thumbnail, resolution, exit: exit) != nil else { return }
        layout()
    }

    /// Quit with auto-save on: applies the dismissal rule to every thumbnail, without animation. Returns false
    /// if any save failed; each failed capture is then open in an editor showing the error. Call it only when
    /// nothing else can cancel the quit afterwards except a failed save.
    func resolveAllForQuit() -> Bool {
        var allSaved = true
        for thumbnail in thumbnails where finish(thumbnail, .dismiss, exit: .none) == false {
            allSaved = false
        }
        return allSaved
    }

    /// Quit with auto-save off, once quitting is certain (the dismissal rule then discards), and the last resort
    /// in `applicationWillTerminate`: discards whatever is left, without animation.
    func discardAll() {
        for thumbnail in thumbnails { _ = finish(thumbnail, .discard, exit: .none) }
    }

    /// Stops every timer, e.g. while the quit prompt is up, so no thumbnail goes away behind it.
    func pauseTimers() {
        timersPaused = true
        for thumbnail in thumbnails { thumbnail.stopTimer() }
    }

    /// Undoes `pauseTimers`: each idle thumbnail gets its full lifetime again.
    func resumeTimers() {
        timersPaused = false
        for thumbnail in thumbnails { restartTimerIfIdle(thumbnail) }
    }

    /// (Re)starts the lifetime at full length unless the thumbnail is hovered, being swiped, busy (menu, panel,
    /// picker, alert or drag), resolved, or timers are paused.
    private func restartTimerIfIdle(_ thumbnail: Thumbnail) {
        guard !thumbnail.resolved, !thumbnail.isHovered, !thumbnail.isSwiping, thumbnail.busyCount == 0,
              !timersPaused else { return }
        thumbnail.startTimer()
    }

    /// Something that must not be interrupted by the timer starts: its menu, a Save panel, share picker or alert,
    /// or a drag. Nests (the menu is still counted when its Save… item opens the panel).
    private func beginBusy(_ thumbnail: Thumbnail) {
        thumbnail.busyCount += 1
        thumbnail.stopTimer()
    }

    /// Undoes one `beginBusy`; the last one re-syncs hover and restarts the timer at its full lifetime.
    private func endBusy(_ thumbnail: Thumbnail) {
        assert(thumbnail.busyCount > 0, "endBusy without beginBusy")
        thumbnail.busyCount = max(0, thumbnail.busyCount - 1)
        guard thumbnail.busyCount == 0, !thumbnail.resolved else { return }
        syncHover(thumbnail)
        restartTimerIfIdle(thumbnail)
    }

    // MARK: - Resolving

    enum Exit {
        case none, fade, slideRight
    }

    /// Marks `thumbnail` resolved, removes it and its panel, then acts on `resolution`. Returns nil if it was
    /// already resolved, else whether everything succeeded (false: a save failed and the editor opened).
    private func finish(_ thumbnail: Thumbnail, _ resolution: ThumbnailResolution, exit: Exit) -> Bool? {
        guard !thumbnail.resolved else { return nil }
        thumbnail.resolved = true
        thumbnail.stopTimer()
        thumbnails.removeAll { $0 === thumbnail }
        remove(thumbnail.panel, exit: exit)

        switch resolution {
        case .openEditor:
            openEditor(for: thumbnail, failure: nil)
            return true
        case .discard:
            thumbnail.deleteCaptureFile()
            return true
        case .dismiss:
            switch ThumbnailDismissal.outcome(autoSaveOnClose: SettingsKeys.autoSavesOnClose) {
            case .discard:
                thumbnail.deleteCaptureFile()
                return true
            case .save:
                switch ScreenshotSaver.save(thumbnail.document, capturedAt: thumbnail.capturedAt) {
                case .success:
                    thumbnail.deleteCaptureFile()
                    return true
                case .failure(let failure):
                    // Nothing is lost: the capture opens in the editor, which says why the save failed.
                    openEditor(for: thumbnail, failure: failure)
                    return false
                }
            }
        }
    }

    private func openEditor(for thumbnail: Thumbnail, failure: Error?) {
        let editor = AppCoordinator.shared.openEditor(image: thumbnail.image, scale: thumbnail.scale, title: nil,
                                                      captureURL: thumbnail.captureURL,
                                                      createdAt: thumbnail.capturedAt)
        if let failure { editor.showSaveFailed(failure, advice: Self.saveFailedAdvice) }
    }

    private static let saveFailedAdvice =
        "Save it elsewhere with ⌘S, or choose another screenshot folder in ⇧⌘5 → Options."

    private func remove(_ panel: ThumbnailPanel, exit: Exit) {
        guard exit != .none, !Self.reduceMotion, let screen = panel.screen ?? NSScreen.main else {
            panel.close()
            return
        }
        var target = panel.frame
        if exit == .slideRight { target.origin.x = screen.frame.maxX + Self.margin }
        NSAnimationContext.runAnimationGroup({ context in
            context.duration = Self.moveDuration
            context.timingFunction = CAMediaTimingFunction(name: .easeIn)
            panel.animator().setFrame(target, display: true)
            panel.animator().alphaValue = 0
        }, completionHandler: {
            MainActor.assumeIsolated { panel.close() }
        })
    }

    // MARK: - Gestures

    private func wire(_ thumbnail: Thumbnail) {
        thumbnail.onTimeout = { [weak self, weak thumbnail] in
            guard let self, let thumbnail else { return }
            self.resolve(thumbnail, .dismiss, exit: .slideRight)
        }
        let view = thumbnail.view
        view.onClick = { [weak self, weak thumbnail] in
            guard let self, let thumbnail else { return }
            self.resolve(thumbnail, .openEditor, exit: .none)
        }
        view.onClose = { [weak self, weak thumbnail] in
            guard let self, let thumbnail else { return }
            self.resolve(thumbnail, .dismiss)
        }
        view.onHover = { [weak self, weak thumbnail] inside in
            guard let self, let thumbnail, !thumbnail.resolved else { return }
            thumbnail.isHovered = inside
            // Hovering pauses the timer; leaving restarts it at the full lifetime.
            if inside { thumbnail.stopTimer() } else { self.restartTimerIfIdle(thumbnail) }
        }
        view.onSwipeMoved = { [weak thumbnail] dx in
            guard let thumbnail, !thumbnail.resolved else { return }
            thumbnail.isSwiping = true
            thumbnail.stopTimer()
            var frame = thumbnail.home
            frame.origin.x += max(0, dx)
            thumbnail.panel.setFrame(frame, display: true)
        }
        view.onSwipeEnded = { [weak self, weak thumbnail] dx in
            guard let self, let thumbnail, !thumbnail.resolved else { return }
            thumbnail.isSwiping = false
            if ThumbnailGesture.swipeDismisses(dx: dx) {
                self.resolve(thumbnail, .dismiss, exit: .slideRight)
            } else {
                self.move(thumbnail, to: thumbnail.home, animated: true)  // spring back
                self.restartTimerIfIdle(thumbnail)
            }
        }
        view.onDragOut = { [weak self, weak thumbnail] event in
            guard let self, let thumbnail, !thumbnail.resolved else { return }
            self.beginDrag(thumbnail, event: event)
        }
        view.onDragEnded = { [weak self, weak thumbnail] operation in
            guard let self, let thumbnail else { return }
            self.endDrag(thumbnail, operation: operation)
        }
        view.onContextMenu = { [weak self, weak thumbnail] event in
            guard let self, let thumbnail, !thumbnail.resolved else { return }
            self.showMenu(for: thumbnail, event: event)
        }
    }

    // MARK: - Drag-out

    /// Writes the PNG to a share temp file and drags it (file URL + PNG data, the thumbnail as drag image) with
    /// the panel hidden. If the file can't be written there is nothing to drag: a beep, and the thumbnail stays.
    private func beginDrag(_ thumbnail: Thumbnail, event: NSEvent) {
        let file: ShareFile.Written
        do {
            file = try ShareFile.write(thumbnail.document, capturedAt: thumbnail.capturedAt)
        } catch {
            NSLog("MarkShot: couldn’t write the drag-out file: %@", error.localizedDescription)
            NSSound.beep()
            return
        }
        let item = NSPasteboardItem()
        item.setString(file.url.absoluteString, forType: .fileURL)
        item.setData(file.png, forType: .png)
        let view = thumbnail.view
        let draggingItem = NSDraggingItem(pasteboardWriter: item)
        draggingItem.setDraggingFrame(view.bounds, contents: NSImage(cgImage: thumbnail.image, size: view.bounds.size))

        beginBusy(thumbnail)
        thumbnail.panel.alphaValue = 0
        thumbnail.panel.ignoresMouseEvents = true
        let session = view.beginDraggingSession(with: [draggingItem], event: event, source: view)
        session.animatesToStartingPositionsOnCancelOrFail = true
    }

    /// A drop (any operation) → the dismissal rule; a cancelled drag → the thumbnail shows again with a full
    /// lifetime. The dropped file stays in the share temp folder until the next launch.
    private func endDrag(_ thumbnail: Thumbnail, operation: NSDragOperation) {
        guard !thumbnail.resolved else { return }
        if !operation.isEmpty {
            resolve(thumbnail, .dismiss, exit: .none)
            return
        }
        thumbnail.panel.alphaValue = 1
        thumbnail.panel.ignoresMouseEvents = false
        endBusy(thumbnail)
    }

    // MARK: - Context menu

    /// Pops up Open in Editor, Copy, Save…, Share…, Delete. The timer is paused while the menu (and whatever its
    /// item opens) is up; closing it without a choice restarts the timer.
    private func showMenu(for thumbnail: Thumbnail, event: NSEvent) {
        let menu = NSMenu()
        menu.autoenablesItems = false
        func add(_ title: String, _ action: @escaping (ThumbnailController, Thumbnail) -> Void) {
            menu.addItem(ThumbnailMenuItem(title: title) { [weak self, weak thumbnail] in
                guard let self, let thumbnail, !thumbnail.resolved else { return }
                action(self, thumbnail)
            })
        }
        add("Open in Editor") { controller, thumbnail in controller.resolve(thumbnail, .openEditor, exit: .none) }
        add("Copy") { controller, thumbnail in controller.copy(thumbnail) }
        add("Save…") { controller, thumbnail in controller.save(thumbnail) }
        add("Share…") { controller, thumbnail in controller.share(thumbnail) }
        menu.addItem(.separator())
        add("Delete") { controller, thumbnail in controller.resolve(thumbnail, .discard) }

        beginBusy(thumbnail)
        NSMenu.popUpContextMenu(menu, with: event, for: thumbnail.view)
        // Ended on the next turn of the run loop, after the chosen item (if any) ran and began its own busy state,
        // so the timer never restarts between the menu closing and a Save panel or share picker opening.
        Task { @MainActor [weak self, weak thumbnail] in
            guard let self, let thumbnail else { return }
            self.endBusy(thumbnail)
        }
    }

    /// Copy (as the editor's ⌘C, full resolution), then the dismissal rule. If the clipboard write fails, an
    /// alert says so and the thumbnail stays.
    private func copy(_ thumbnail: Thumbnail) {
        if Exporter.copy(thumbnail.document, scale: .full) {
            resolve(thumbnail, .dismiss)
            return
        }
        beginBusy(thumbnail)
        runWithAppActive {
            let alert = NSAlert()
            alert.alertStyle = .warning
            alert.messageText = "Couldn’t copy the image"
            alert.informativeText = "The image couldn’t be put on the clipboard. Try again."
            alert.runModal()
        }
        endBusy(thumbnail)
    }

    /// Save…: an app-modal save panel at the screenshot folder, named for the capture time. Saved → the
    /// thumbnail goes away without another (auto-)save; cancelled → it stays with a fresh timer; a failed write
    /// → an alert, and it stays.
    private func save(_ thumbnail: Thumbnail) {
        beginBusy(thumbnail)
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.png]
        panel.directoryURL = ScreenshotFolder.current()
        panel.nameFieldStringValue = Exporter.defaultFileName(for: thumbnail.capturedAt)
        let saved = runWithAppActive { () -> Bool in
            guard panel.runModal() == .OK, let url = panel.url else { return false }
            do {
                try Exporter.save(thumbnail.document, to: url)
                return true
            } catch {
                NSAlert(error: error).runModal()
                return false
            }
        }
        // `resolve` does nothing if the thumbnail was resolved meanwhile (e.g. quit or overflow).
        if saved { resolve(thumbnail, .discard) } else { endBusy(thumbnail) }
    }

    /// Share…: writes a share temp file and opens the standard share picker anchored to the thumbnail. MarkShot is
    /// activated first, as services such as AirDrop and Messages show their sheet in MarkShot's process. A chosen
    /// service keeps the thumbnail (busy) and MarkShot active so that sheet can take input; once the service
    /// reports it shared → the dismissal rule, and if it fails or the user cancels its sheet → the thumbnail
    /// stays and its timer restarts. No service chosen → the same as a cancel. Focus goes back to the app that
    /// had it at the end, unless the user moved on.
    private func share(_ thumbnail: Thumbnail) {
        let url: URL
        do {
            url = try ShareFile.write(thumbnail.document, capturedAt: thumbnail.capturedAt).url
        } catch {
            beginBusy(thumbnail)
            runWithAppActive {
                let alert = NSAlert()
                alert.alertStyle = .warning
                alert.messageText = "Couldn’t share the image"
                alert.informativeText = error.localizedDescription
                alert.runModal()
            }
            endBusy(thumbnail)
            return
        }
        beginBusy(thumbnail)
        let previous = NSWorkspace.shared.frontmostApplication
        NSApp.activate()
        let picker = NSSharingServicePicker(items: [url])
        // The controller owns the picker and its delegate until the delegate fires, so the callback still arrives
        // if the thumbnail is resolved (overflow, quit) and released while the picker is open.
        let session = ThumbnailShareDelegate(picker: picker)
        // The session stays registered until the final callback: no service chosen, or the chosen service's own
        // sheet finished (shared) or failed (including the user cancelling it).
        let finish: (Bool?) -> Void = { [weak self, weak session, weak thumbnail] shared in
            guard let self else { return }
            self.shareSessions.removeAll { $0 === session }
            Self.handBackFocus(to: previous)
            guard let thumbnail else { return }
            if shared == true {
                self.resolve(thumbnail, .dismiss)
            } else {
                self.endBusy(thumbnail)
            }
        }
        session.onChoose = { service in if service == nil { finish(nil) } }
        session.onFinish = { shared in finish(shared) }
        picker.delegate = session
        shareSessions.append(session)
        picker.show(relativeTo: thumbnail.view.bounds, of: thumbnail.view, preferredEdge: .maxY)
    }

    /// Runs `body` (an app-modal panel or alert) with MarkShot active, which the non-activating thumbnail never
    /// makes it, then gives focus back to the app that had it.
    private func runWithAppActive<T>(_ body: () -> T) -> T {
        let previous = NSWorkspace.shared.frontmostApplication
        NSApp.activate()
        defer { Self.handBackFocus(to: previous) }
        return body()
    }

    /// Makes `previous` (the app that was frontmost before MarkShot activated itself) active again, unless that was
    /// MarkShot, it has quit, or MarkShot is no longer active (the user clicked into another app, e.g. while the
    /// non-modal share picker was open: that app keeps focus). MarkShot yields activation first, as cooperative
    /// activation (macOS 14) requires.
    private static func handBackFocus(to previous: NSRunningApplication?) {
        guard NSApp.isActive, let previous, previous != NSRunningApplication.current, !previous.isTerminated
        else { return }
        NSApp.yieldActivation(to: previous)
        previous.activate(options: [])
    }

    // MARK: - Layout

    /// Stacks the thumbnails of each screen with `ThumbnailLayout.frames`, animating moves. Older ones that
    /// don't fit are dismissed by the rule; the newest on a screen always stays, in the corner.
    /// `entering` slides in from the right edge of its screen.
    private func layout(entering: Thumbnail? = nil) {
        var screens: [NSScreen] = []
        for thumbnail in thumbnails {
            let screen = screen(for: thumbnail)
            if let screen, !screens.contains(where: { $0 === screen }) { screens.append(screen) }
        }
        var overflowed: [Thumbnail] = []
        for screen in screens {
            let group = thumbnails.filter { self.screen(for: $0) === screen }
            let visible = screen.visibleFrame
            var (frames, overflow) = ThumbnailLayout.frames(sizes: group.map(\.size), in: visible,
                                                            margin: Self.margin, spacing: Self.spacing)
            if overflow == group.count, let newest = group.last {
                // Not even one fits (a very short screen): keep the newest in the corner anyway.
                overflow = group.count - 1
                frames = [CGRect(x: visible.maxX - Self.margin - newest.size.width, y: visible.minY + Self.margin,
                                 width: newest.size.width, height: newest.size.height)]
            }
            overflowed += group.prefix(overflow)
            for (thumbnail, frame) in zip(group.suffix(group.count - overflow), frames) {
                thumbnail.home = frame
                if thumbnail === entering {
                    var start = frame
                    start.origin.x = screen.frame.maxX + Self.margin
                    thumbnail.panel.setFrame(Self.reduceMotion ? frame : start, display: false)
                    thumbnail.panel.orderFrontRegardless()
                    move(thumbnail, to: frame, animated: true)
                } else if !thumbnail.isSwiping {
                    move(thumbnail, to: frame, animated: true)
                }
            }
        }
        for thumbnail in overflowed { _ = finish(thumbnail, .dismiss, exit: .fade) }
    }

    /// The screen a thumbnail was captured on, or the main screen if that one is gone.
    private func screen(for thumbnail: Thumbnail) -> NSScreen? {
        NSScreen.screens.first { $0.displayID == thumbnail.displayID } ?? NSScreen.main
    }

    /// Moves the panel (animated unless Reduce Motion is on), then syncs the hover state with where the mouse
    /// is: a thumbnail that arrives under a still pointer gets no `mouseEntered`, and one that moves away from
    /// it no `mouseExited`.
    private func move(_ thumbnail: Thumbnail, to frame: CGRect, animated: Bool) {
        let panel = thumbnail.panel
        guard animated, !Self.reduceMotion, panel.frame != frame else {
            panel.setFrame(frame, display: true)
            syncHover(thumbnail)
            return
        }
        NSAnimationContext.runAnimationGroup({ context in
            context.duration = Self.moveDuration
            context.timingFunction = CAMediaTimingFunction(name: .easeOut)
            panel.animator().setFrame(frame, display: true)
        }, completionHandler: { [weak self, weak thumbnail] in
            MainActor.assumeIsolated {
                guard let self, let thumbnail else { return }
                self.syncHover(thumbnail)
            }
        })
    }

    private func syncHover(_ thumbnail: Thumbnail) {
        guard !thumbnail.resolved, !thumbnail.isSwiping else { return }
        thumbnail.view.syncHover()  // reports a change through `onHover`
    }

    private static var reduceMotion: Bool { NSWorkspace.shared.accessibilityDisplayShouldReduceMotion }
}

/// One capture's thumbnail: the capture, its panel and its timer. `resolved` makes every route (click, timer,
/// ×, swipe, overflow, quit, the menu and drag-out) act exactly once.
@MainActor
final class Thumbnail {
    let image: CGImage
    let scale: CGFloat
    /// The temporary capture file; deleted when the thumbnail is saved or discarded, handed to the editor when
    /// it opens.
    let captureURL: URL
    let capturedAt: Date
    let displayID: CGDirectDisplayID?
    let size: CGSize
    let view: ThumbnailView
    let panel: ThumbnailPanel

    var resolved = false
    var isHovered = false
    var isSwiping = false
    /// How many timer-pausing activities are in progress (menu, Save panel, share picker, alert, drag).
    var busyCount = 0
    /// Where the stack puts it; a swipe moves it away from here and springs back to it.
    var home: CGRect = .zero
    /// Called when the lifetime runs out.
    var onTimeout: (() -> Void)?
    private var timer: Timer?

    init(image: CGImage, scale: CGFloat, captureURL: URL, capturedAt: Date, displayID: CGDirectDisplayID?,
         size: CGSize) {
        self.image = image
        self.scale = scale
        self.captureURL = captureURL
        self.capturedAt = capturedAt
        self.displayID = displayID
        self.size = size
        view = ThumbnailView(image: image, size: size)
        panel = ThumbnailPanel(view: view, size: size)
    }

    /// The capture as an unannotated document, for export.
    var document: MarkupDocument { MarkupDocument(image: image, scale: scale) }

    /// (Re)starts the lifetime at its full length.
    func startTimer() {
        timer?.invalidate()
        let timer = Timer(timeInterval: ThumbnailController.lifetime, repeats: false) { [weak self] _ in
            MainActor.assumeIsolated { self?.onTimeout?() }
        }
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    func stopTimer() {
        timer?.invalidate()
        timer = nil
    }

    func deleteCaptureFile() {
        try? FileManager.default.removeItem(at: captureURL)
    }
}

/// A context-menu item that runs a closure.
private final class ThumbnailMenuItem: NSMenuItem {
    private let handler: () -> Void

    init(title: String, handler: @escaping () -> Void) {
        self.handler = handler
        super.init(title: title, action: #selector(fire), keyEquivalent: "")
        target = self
    }

    @available(*, unavailable)
    required init(coder: NSCoder) { fatalError("not used") }

    @objc private func fire() { handler() }
}

/// A thumbnail's open share picker: holds the picker (whose `delegate` is weak), reports the service chosen (nil:
/// closed without a choice) and then, as the chosen service's delegate, whether it shared or failed/was cancelled.
@MainActor
private final class ThumbnailShareDelegate: NSObject, @preconcurrency NSSharingServicePickerDelegate,
                                            NSSharingServiceDelegate {
    let picker: NSSharingServicePicker
    var onChoose: ((NSSharingService?) -> Void)?
    var onFinish: ((Bool) -> Void)?
    private var finished = false

    init(picker: NSSharingServicePicker) {
        self.picker = picker
    }

    func sharingServicePicker(_ picker: NSSharingServicePicker, didChoose service: NSSharingService?) {
        onChoose?(service)
    }

    func sharingServicePicker(_ picker: NSSharingServicePicker,
                              delegateFor sharingService: NSSharingService) -> NSSharingServiceDelegate? {
        self
    }

    func sharingService(_ sharingService: NSSharingService, didShareItems items: [Any]) {
        finish(true)
    }

    func sharingService(_ sharingService: NSSharingService, didFailToShareItems items: [Any], error: Error) {
        finish(false)
    }

    private func finish(_ shared: Bool) {
        guard !finished else { return }
        finished = true
        onFinish?(shared)
    }
}
