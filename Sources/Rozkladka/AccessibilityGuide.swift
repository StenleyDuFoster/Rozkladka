import AppKit
import ApplicationServices

@MainActor
final class AccessibilityGuide: NSWindowController, NSWindowDelegate {
    private static let settingsID = "com.apple.systempreferences"
    private let appURL = Bundle.main.bundleURL
    private let onGranted: () -> Void
    private var timer: Timer?
    private var positionedAlongsideSettings = false

    init(onGranted: @escaping () -> Void) {
        self.onGranted = onGranted
        let panel = NSPanel(contentRect: NSRect(x: 0, y: 0, width: 365, height: 325),
                            styleMask: [.titled, .closable, .nonactivatingPanel],
                            backing: .buffered, defer: false)
        super.init(window: panel)
        panel.title = tr("permission.guide.title")
        panel.delegate = self
        panel.isReleasedWhenClosed = false
        panel.level = .floating
        panel.hidesOnDeactivate = false
        panel.becomesKeyOnlyIfNeeded = true
        panel.contentView = makeContent()
    }

    required init?(coder: NSCoder) { nil }

    func open() {
        guard !AXIsProcessTrusted() else {
            onGranted()
            return
        }
        guard let window else { return }
        positionedAlongsideSettings = positionAlongsideSettings()
        if !positionedAlongsideSettings { window.center() }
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
        heading.font = .systemFont(ofSize: 18, weight: .semibold)
        let instructions = NSTextField(wrappingLabelWithString: tr("permission.guide.instructions"))
        instructions.font = .systemFont(ofSize: 13)

        let icon = DraggableAppIcon(url: appURL, icon: NSApp.applicationIconImage)
        let appName = NSTextField(labelWithString: "Rozkladka")
        appName.font = .systemFont(ofSize: 15, weight: .semibold)
        let location = (appURL.deletingLastPathComponent().path as NSString).abbreviatingWithTildeInPath
        let folder = NSTextField(labelWithString: location)
        folder.font = .systemFont(ofSize: 11)
        folder.textColor = .secondaryLabelColor
        folder.lineBreakMode = .byTruncatingMiddle
        folder.toolTip = appURL.path
        let names = NSStackView(views: [appName, folder])
        names.orientation = .vertical
        names.alignment = .leading
        names.spacing = 4
        folder.widthAnchor.constraint(lessThanOrEqualToConstant: 205).isActive = true
        let row = NSStackView(views: [icon, names, NSView()])
        row.alignment = .centerY
        row.spacing = 10

        let card = NSBox()
        card.boxType = .custom
        card.titlePosition = .noTitle
        card.cornerRadius = 12
        card.fillColor = NSColor.controlAccentColor.withAlphaComponent(0.08)
        card.borderColor = NSColor.controlAccentColor.withAlphaComponent(0.4)
        card.contentViewMargins = NSSize(width: 8, height: 3)
        card.contentView = row

        let staleEntry = NSTextField(wrappingLabelWithString: tr("permission.guide.stale"))
        staleEntry.font = .systemFont(ofSize: 12)
        staleEntry.textColor = .secondaryLabelColor

        let finder = NSButton(title: tr("permission.guide.finder"), target: self, action: #selector(revealApp))
        let settings = NSButton(title: tr("permission.guide.settings"), target: self,
                                action: #selector(openAccessibilitySettings))
        let actions = NSStackView(views: [finder, NSView(), settings])
        actions.alignment = .centerY

        let stack = NSStackView(views: [heading, instructions, card, staleEntry, actions])
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 13
        let content = NSView()
        content.addSubview(stack)
        stack.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: content.leadingAnchor, constant: 18),
            stack.trailingAnchor.constraint(equalTo: content.trailingAnchor, constant: -18),
            stack.topAnchor.constraint(equalTo: content.topAnchor, constant: 18),
            stack.bottomAnchor.constraint(lessThanOrEqualTo: content.bottomAnchor, constant: -18)
        ])
        for row in [instructions, card, staleEntry, actions] {
            row.widthAnchor.constraint(equalTo: stack.widthAnchor).isActive = true
        }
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
            x = visible.maxX - size.width - 10
        }
        window.setFrameOrigin(CGPoint(x: x, y: y))
        return true
    }
}

@MainActor
private final class DraggableAppIcon: NSView, NSDraggingSource {
    private let url: URL
    private let icon: NSImage

    init(url: URL, icon: NSImage) {
        self.url = url
        self.icon = icon
        super.init(frame: .zero)
        setAccessibilityElement(true)
        setAccessibilityRole(.image)
        setAccessibilityLabel(tr("permission.guide.drag"))
        toolTip = tr("permission.guide.drag")
    }

    required init?(coder: NSCoder) { nil }

    override var intrinsicContentSize: NSSize { NSSize(width: 72, height: 72) }

    override func draw(_ dirtyRect: NSRect) {
        icon.draw(in: bounds.insetBy(dx: 4, dy: 4))
    }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func resetCursorRects() {
        addCursorRect(bounds, cursor: .openHand)
    }

    override func mouseDown(with event: NSEvent) {}

    override func mouseDragged(with event: NSEvent) {
        let item = NSDraggingItem(pasteboardWriter: url as NSURL)
        item.setDraggingFrame(bounds, contents: icon)
        let session = beginDraggingSession(with: [item], event: event, source: self)
        session.animatesToStartingPositionsOnCancelOrFail = true
    }

    func draggingSession(_ session: NSDraggingSession, sourceOperationMaskFor context: NSDraggingContext)
        -> NSDragOperation { .copy }
}
