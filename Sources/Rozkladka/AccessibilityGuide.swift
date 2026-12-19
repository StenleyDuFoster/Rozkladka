import AppKit
import ApplicationServices

@MainActor
final class AccessibilityGuide: NSWindowController, NSWindowDelegate {
    private static let width: CGFloat = 416
    private static let margin: CGFloat = 22
    private static let settingsID = "com.apple.systempreferences"
    private let appURL = Bundle.main.bundleURL
    private let onGranted: () -> Void
    private var timer: Timer?
    private var positionedAlongsideSettings = false

    init(onGranted: @escaping () -> Void) {
        self.onGranted = onGranted
        let panel = NSPanel(contentRect: NSRect(x: 0, y: 0, width: Self.width, height: 308),
                            styleMask: [.titled, .closable, .nonactivatingPanel],
                            backing: .buffered, defer: false)
        super.init(window: panel)
        panel.title = tr("accessibility.title")
        panel.delegate = self
        panel.isReleasedWhenClosed = false
        panel.level = .floating
        panel.hidesOnDeactivate = false
        panel.becomesKeyOnlyIfNeeded = true
        let content = makeContent()
        let contentSize = content.frame.size
        panel.contentView = content
        panel.setContentSize(contentSize)
    }

    required init?(coder: NSCoder) { nil }

    func open() {
        guard !AXIsProcessTrusted() else {
            onGranted()
            return
        }
        guard let window else { return }
        positionedAlongsideSettings = positionAlongsideSettings()
        if !positionedAlongsideSettings, let screen = window.screen ?? NSScreen.main {
            let frame = screen.visibleFrame
            window.setFrameOrigin(NSPoint(x: frame.minX + 16, y: frame.midY - window.frame.height / 2))
        }
        window.orderFrontRegardless()
        openAccessibilitySettings()
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: 0.55, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.refresh() }
        }
    }

    func windowWillClose(_ notification: Notification) {
        timer?.invalidate()
        timer = nil
    }

    private func refresh() {
        guard let window else { return }
        if AXIsProcessTrusted() {
            window.close()
            onGranted()
            return
        }
        let frontmost = NSWorkspace.shared.frontmostApplication
        let showingSetup = frontmost?.bundleIdentifier == Self.settingsID
            || frontmost?.processIdentifier == ProcessInfo.processInfo.processIdentifier
        if showingSetup {
            if !positionedAlongsideSettings {
                positionedAlongsideSettings = positionAlongsideSettings()
            }
            if !window.isVisible { window.orderFrontRegardless() }
        } else if window.isVisible {
            window.orderOut(nil)
        }
    }

    private func makeContent() -> NSView {
        let heading = NSTextField(labelWithString: tr("permission.guide.title"))
        heading.font = .systemFont(ofSize: 20, weight: .semibold)

        let instructions = NSTextField(wrappingLabelWithString: tr("permission.guide.instructions"))
        instructions.font = .systemFont(ofSize: 13)
        instructions.textColor = .secondaryLabelColor

        let card = DraggableAppCard(url: appURL, icon: NSApp.applicationIconImage)

        let staleEntry = NSTextField(wrappingLabelWithString: tr("permission.guide.stale"))
        staleEntry.font = .systemFont(ofSize: 12)
        staleEntry.textColor = .secondaryLabelColor

        let finder = NSButton(title: tr("permission.guide.finder"), target: self, action: #selector(revealApp))
        let settings = NSButton(title: tr("permission.guide.settings"), target: self,
                                action: #selector(openAccessibilitySettings))
        let actions = NSStackView(views: [finder, NSView(), settings])
        actions.alignment = .centerY
        actions.spacing = 12

        let textWidth = Self.width - 2 * Self.margin
        instructions.preferredMaxLayoutWidth = textWidth
        staleEntry.preferredMaxLayoutWidth = textWidth
        let stack = NSStackView(views: [heading, instructions, card, staleEntry, actions])
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 14
        let content = NSView(frame: NSRect(x: 0, y: 0, width: Self.width, height: 308))
        content.addSubview(stack)
        stack.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: content.leadingAnchor, constant: Self.margin),
            stack.trailingAnchor.constraint(equalTo: content.trailingAnchor, constant: -Self.margin),
            stack.topAnchor.constraint(equalTo: content.topAnchor, constant: 20),
            stack.bottomAnchor.constraint(lessThanOrEqualTo: content.bottomAnchor, constant: -20)
        ])
        for row in [instructions, card, staleEntry, actions] {
            row.widthAnchor.constraint(equalTo: stack.widthAnchor).isActive = true
        }
        let neededHeight = ceil(stack.fittingSize.height) + 40
        content.setFrameSize(NSSize(width: Self.width, height: max(neededHeight, 284)))
        return content
    }

    @objc private func revealApp() {
        NSWorkspace.shared.activateFileViewerSelecting([appURL])
    }

    @objc private func openAccessibilitySettings() {
        let workspace = NSWorkspace.shared
        if let page = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility"),
           workspace.open(page) { return }
        if let settings = workspace.urlForApplication(withBundleIdentifier: Self.settingsID) {
            workspace.open(settings)
        }
    }

    private func positionAlongsideSettings() -> Bool {
        guard let window, let primary = NSScreen.screens.first,
              let settings = NSRunningApplication.runningApplications(withBundleIdentifier: Self.settingsID).first,
              let entries = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements],
                                                      kCGNullWindowID) as? [[String: Any]] else { return false }
        let frames = entries.compactMap { entry -> CGRect? in
            guard entry[kCGWindowOwnerPID as String] as? pid_t == settings.processIdentifier,
                  entry[kCGWindowLayer as String] as? Int == 0,
                  let bounds = entry[kCGWindowBounds as String] as? [String: CGFloat],
                  let x = bounds["X"], let y = bounds["Y"],
                  let width = bounds["Width"], let height = bounds["Height"] else { return nil }
            return CGRect(x: x, y: primary.frame.maxY - y - height, width: width, height: height)
        }
        guard let settingsFrame = frames.max(by: { $0.width * $0.height < $1.width * $1.height }),
              let screen = NSScreen.screens.first(where: { $0.frame.contains(CGPoint(
                  x: settingsFrame.midX, y: settingsFrame.midY)) }) else { return false }
        let visible = screen.visibleFrame
        let size = window.frame.size
        let y = max(visible.minY + 10, min(settingsFrame.maxY, visible.maxY - 10) - size.height)
        let x: CGFloat
        if settingsFrame.maxX + size.width + 12 <= visible.maxX {
            x = settingsFrame.maxX + 8
        } else if settingsFrame.minX - size.width - 12 >= visible.minX {
            x = settingsFrame.minX - size.width - 8
        } else {
            x = visible.minX + 10
        }
        window.setFrameOrigin(CGPoint(x: x, y: y))
        return true
    }
}

@MainActor
private final class DraggableAppCard: NSView, NSDraggingSource {
    private let url: URL
    private let iconView: NSImageView

    init(url: URL, icon: NSImage) {
        self.url = url
        self.iconView = NSImageView(image: icon)
        super.init(frame: .zero)

        let name = NSTextField(labelWithString: "Rozkladka")
        name.font = .systemFont(ofSize: 15, weight: .semibold)
        let location = (url.deletingLastPathComponent().path as NSString).abbreviatingWithTildeInPath
        let folder = NSTextField(labelWithString: location)
        folder.font = .systemFont(ofSize: 12)
        folder.textColor = .secondaryLabelColor
        folder.lineBreakMode = .byTruncatingMiddle
        folder.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        let grip = NSImageView(image: NSImage(systemSymbolName: "hand.point.up.left",
                                              accessibilityDescription: nil) ?? NSImage())
        grip.symbolConfiguration = .init(pointSize: 16, weight: .medium)
        grip.contentTintColor = .secondaryLabelColor

        let labels = NSStackView(views: [name, folder])
        labels.orientation = .vertical
        labels.alignment = .leading
        labels.spacing = 4
        iconView.imageScaling = .scaleProportionallyUpOrDown
        for view in [iconView, labels, grip] {
            addSubview(view)
            view.translatesAutoresizingMaskIntoConstraints = false
        }
        NSLayoutConstraint.activate([
            heightAnchor.constraint(equalToConstant: 78),
            iconView.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 13),
            iconView.centerYAnchor.constraint(equalTo: centerYAnchor),
            iconView.widthAnchor.constraint(equalToConstant: 52),
            iconView.heightAnchor.constraint(equalToConstant: 52),
            labels.leadingAnchor.constraint(equalTo: iconView.trailingAnchor, constant: 12),
            labels.centerYAnchor.constraint(equalTo: centerYAnchor),
            labels.trailingAnchor.constraint(equalTo: grip.leadingAnchor, constant: -12),
            folder.widthAnchor.constraint(equalTo: labels.widthAnchor),
            grip.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -16),
            grip.centerYAnchor.constraint(equalTo: centerYAnchor),
            grip.widthAnchor.constraint(equalToConstant: 20),
            grip.heightAnchor.constraint(equalToConstant: 20)
        ])
        setAccessibilityElement(true)
        setAccessibilityRole(.image)
        setAccessibilityLabel("Rozkladka")
        setAccessibilityHelp(tr("permission.guide.drag"))
        toolTip = url.path
    }

    required init?(coder: NSCoder) { nil }

    override func draw(_ dirtyRect: NSRect) {
        let outline = NSBezierPath(roundedRect: bounds.insetBy(dx: 0.5, dy: 0.5), xRadius: 12, yRadius: 12)
        NSColor.controlAccentColor.withAlphaComponent(0.08).setFill()
        outline.fill()
        NSColor.controlAccentColor.withAlphaComponent(0.42).setStroke()
        outline.lineWidth = 1
        outline.stroke()
    }

    override func hitTest(_ point: NSPoint) -> NSView? {
        super.hitTest(point).map { _ in self }
    }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func resetCursorRects() {
        addCursorRect(bounds, cursor: .openHand)
    }

    override func mouseDown(with event: NSEvent) {}

    override func mouseDragged(with event: NSEvent) {
        let item = NSDraggingItem(pasteboardWriter: url as NSURL)
        item.setDraggingFrame(iconView.convert(iconView.bounds, to: self), contents: iconView.image)
        let session = beginDraggingSession(with: [item], event: event, source: self)
        session.animatesToStartingPositionsOnCancelOrFail = true
    }

    func draggingSession(_ session: NSDraggingSession, sourceOperationMaskFor context: NSDraggingContext)
        -> NSDragOperation { .copy }
}
