import AppKit
@preconcurrency import ApplicationServices

@MainActor
final class OnboardingWindow: NSWindowController, NSWindowDelegate {
    private let loginItem = LoginItemControl(frame: .zero)
    private let shortcutHint = NSTextField(wrappingLabelWithString: "")
    private let permissionButton = NSButton()
    private let completed: () -> Void
    private let requestPermission: () -> Void
    private let openSettings: () -> Void

    init(completed: @escaping () -> Void, requestPermission: @escaping () -> Void,
         openSettings: @escaping () -> Void) {
        self.completed = completed
        self.requestPermission = requestPermission
        self.openSettings = openSettings
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 530, height: 545),
                              styleMask: [.titled, .closable], backing: .buffered, defer: false)
        super.init(window: window)
        window.title = "Rozkladka"
        window.delegate = self
        window.isReleasedWhenClosed = false
        window.contentView = makeContent()
        window.center()
    }

    required init?(coder: NSCoder) { nil }

    func open(shortcut: Shortcut) {
        shortcutHint.stringValue = tr("welcome.shortcut.body", shortcut.label)
        refresh()
        NSApp.activate(ignoringOtherApps: true)
        window?.makeKeyAndOrderFront(nil)
        if !NSApp.isActive { window?.orderFrontRegardless() }
    }

    func windowDidBecomeKey(_ notification: Notification) {
        refresh()
    }

    func windowWillClose(_ notification: Notification) {
        completed()
    }

    private func refresh() {
        loginItem.refresh()
        let trusted = AXIsProcessTrusted()
        permissionButton.title = trusted ? tr("welcome.permission.enabled") : tr("welcome.permission.button")
        permissionButton.isEnabled = !trusted
    }

    private func makeContent() -> NSView {
        let headline = NSTextField(labelWithString: tr("welcome.title"))
        headline.font = .systemFont(ofSize: 26, weight: .bold)
        let icon = NSImageView(image: NSApp.applicationIconImage)
        icon.imageScaling = .scaleProportionallyUpOrDown
        icon.widthAnchor.constraint(equalToConstant: 42).isActive = true
        icon.heightAnchor.constraint(equalToConstant: 42).isActive = true
        icon.setAccessibilityElement(false)
        let header = NSStackView(views: [icon, headline])
        header.spacing = 12

        permissionButton.bezelStyle = .rounded
        permissionButton.target = self
        permissionButton.action = #selector(grantAccess)
        let shortcut = section(tr("welcome.shortcut"), explanation: shortcutHint)
        let permission = section(tr("welcome.permission"),
                                 explanation: NSTextField(wrappingLabelWithString: tr("welcome.permission.body")),
                                 control: permissionButton)
        let context = section(tr("context.title"),
                              explanation: NSTextField(wrappingLabelWithString: tr("welcome.context")))
        let settings = NSButton(title: tr("menu.settings"), target: self, action: #selector(showSettings))
        let done = NSButton(title: tr("welcome.done"), target: self, action: #selector(closeWindow))
        done.keyEquivalent = "\r"
        let actions = NSStackView(views: [settings, NSView(), done])
        actions.alignment = .centerY

        let divider = NSBox()
        divider.boxType = .separator
        let stack = vertical([header, shortcut, permission, context, divider, loginItem, actions], spacing: 15)
        let view = NSView()
        view.addSubview(stack)
        stack.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 26),
            stack.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -26),
            stack.topAnchor.constraint(equalTo: view.topAnchor, constant: 24),
            stack.bottomAnchor.constraint(lessThanOrEqualTo: view.bottomAnchor, constant: -24)
        ])
        for row in [shortcut, permission, context, divider, loginItem, actions] {
            row.widthAnchor.constraint(equalTo: stack.widthAnchor).isActive = true
        }
        let desiredHeight = stack.heightAnchor.constraint(equalTo: view.heightAnchor, constant: -48)
        desiredHeight.priority = .defaultLow
        desiredHeight.isActive = true
        return view
    }

    private func section(_ title: String, explanation: NSTextField, control: NSView? = nil) -> NSView {
        let heading = NSTextField(labelWithString: title)
        heading.font = .systemFont(ofSize: 15, weight: .semibold)
        explanation.textColor = .secondaryLabelColor
        explanation.font = .systemFont(ofSize: 13)
        let views: [NSView] = [heading, explanation]
        let stack = vertical(control.map { views + [$0] } ?? views, spacing: 5)
        explanation.widthAnchor.constraint(equalTo: stack.widthAnchor).isActive = true
        return stack
    }

    private func vertical(_ views: [NSView], spacing: CGFloat) -> NSStackView {
        let stack = NSStackView(views: views)
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = spacing
        return stack
    }

    @objc private func grantAccess() {
        requestPermission()
        refresh()
    }

    @objc private func showSettings() {
        window?.close()
        openSettings()
    }

    @objc private func closeWindow() {
        window?.close()
    }
}
