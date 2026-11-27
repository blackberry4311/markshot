import AppKit

/// A small "Copied" pill over the canvas. `flash()` shows it for 1.2 s, then fades it out;
/// flashing again while it is shown restarts the timer. It never takes clicks.
@MainActor
final class CopiedPillView: NSView {
    private static let visibleDuration: Duration = .seconds(1.2)
    private static let fadeDuration: TimeInterval = 0.25

    private var hideTask: Task<Void, Never>?

    init() {
        super.init(frame: .zero)
        wantsLayer = true
        layer?.backgroundColor = NSColor.black.withAlphaComponent(0.75).cgColor
        layer?.cornerRadius = 14
        alphaValue = 0

        let label = NSTextField(labelWithString: "Copied")
        label.font = .systemFont(ofSize: 13, weight: .semibold)
        label.textColor = .white
        label.translatesAutoresizingMaskIntoConstraints = false
        addSubview(label)
        NSLayoutConstraint.activate([
            label.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 14),
            label.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -14),
            label.topAnchor.constraint(equalTo: topAnchor, constant: 6),
            label.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -6),
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    func flash() {
        hideTask?.cancel()
        layer?.removeAllAnimations()  // stop a fade in progress
        alphaValue = 1
        NSAccessibility.post(element: self, notification: .announcementRequested,
                             userInfo: [.announcement: "Copied", .priority: NSAccessibilityPriorityLevel.high.rawValue])
        hideTask = Task { [weak self] in
            try? await Task.sleep(for: Self.visibleDuration)
            guard !Task.isCancelled, let self else { return }
            NSAnimationContext.runAnimationGroup({ context in
                context.duration = Self.fadeDuration
                self.animator().alphaValue = 0
            }, completionHandler: nil)
        }
    }
}
