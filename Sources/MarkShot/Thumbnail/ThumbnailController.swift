import AppKit
import MarkShotCore

/// How a thumbnail goes away.
enum ThumbnailResolution {
    /// Open the editor for the capture; the editor owns the temporary file from then on.
    case openEditor
    /// The dismissal rule (`ThumbnailDismissal`): saved to the screenshot folder when auto-save is on, else
    /// discarded. A failed save opens the editor with the error instead.
    case dismiss
    /// Discarded without saving (the temporary file is deleted).
    case discard
}

/// The floating thumbnails shown after a capture: one panel each, stacked up from the bottom-right corner of
/// the screen they were captured on, newest in the corner. Each lives for `lifetime` seconds (paused while the
/// mouse is over it) and is resolved exactly once: click → editor; timer, ×, swipe, overflow or quit → the
/// dismissal rule.
@MainActor
final class ThumbnailController {
    static let shared = ThumbnailController()

    static let lifetime: TimeInterval = 5
    private static let margin: CGFloat = 16
    private static let spacing: CGFloat = 8
    private static let moveDuration: TimeInterval = 0.25

    /// Showing thumbnails, oldest first, across all screens.
    private var thumbnails: [Thumbnail] = []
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

    /// (Re)starts the lifetime at full length unless the thumbnail is hovered, being swiped, resolved, or timers
    /// are paused.
    private func restartTimerIfIdle(_ thumbnail: Thumbnail) {
        guard !thumbnail.resolved, !thumbnail.isHovered, !thumbnail.isSwiping, !timersPaused else { return }
        thumbnail.startTimer()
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
                let document = MarkupDocument(image: thumbnail.image, scale: thumbnail.scale)
                switch ScreenshotSaver.save(document, capturedAt: thumbnail.capturedAt) {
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
        // Drag-out (to another app or Finder) is not handled yet: `view.onDragOut` is left unset.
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
/// ×, swipe, overflow, quit, and later the menu and drag-out) act exactly once.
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
