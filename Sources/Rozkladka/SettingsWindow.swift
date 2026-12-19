import AppKit
import ApplicationServices
import Carbon
import LayoutCore

@MainActor
final class SettingsWindow: NSWindowController, NSWindowDelegate {
    private let preferences: Preferences
    private let saveShortcut: (Shortcut) -> Bool
    private let requestPermission: () -> Void
    private let accessIcon = NSImageView()
    private let accessStatus = NSTextField(labelWithString: "")
    private let accessButton = NSButton()
    private let shortcutValue = NSTextField(labelWithString: "")
    private let shortcutStatus = NSTextField(wrappingLabelWithString: "")
    private let recordButton = NSButton()
    private let loginItem = LoginItemControl(frame: .zero)
    private let layoutRows = NSStackView()
    private let switchAfterCorrection = NSButton(checkboxWithTitle: tr("layouts.switchAfterCorrection"),
                                                target: nil, action: nil)
    private let contextLayout = NSPopUpButton()
    private var recorder: Any?

    init(preferences: Preferences, saveShortcut: @escaping (Shortcut) -> Bool,
         requestPermission: @escaping () -> Void) {
        self.preferences = preferences
        self.saveShortcut = saveShortcut
        self.requestPermission = requestPermission
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 610, height: 565),
                              styleMask: [.titled, .closable, .miniaturizable, .resizable],
                              backing: .buffered, defer: false)
        super.init(window: window)
        window.title = tr("settings.title")
        window.minSize = NSSize(width: 520, height: 430)
        window.isReleasedWhenClosed = false
        window.delegate = self
        window.contentView = makeContent()
        window.center()
        window.setFrameAutosaveName("RozkladkaSettings")
    }

    required init?(coder: NSCoder) { nil }

    func open() {
        refresh()
        NSApp.activate(ignoringOtherApps: true)
        window?.makeKeyAndOrderFront(nil)
        if !NSApp.isActive { window?.orderFrontRegardless() }
    }

    func refreshAccessibility() {
        let granted = AXIsProcessTrusted()
        accessIcon.image = NSImage(systemSymbolName: granted ? "checkmark.circle.fill" : "exclamationmark.circle",
                                   accessibilityDescription: nil)
        accessIcon.contentTintColor = granted ? .systemGreen : .systemOrange
        accessStatus.stringValue = granted ? tr("accessibility.granted") : tr("accessibility.missing")
        accessButton.isHidden = granted
    }

    func showShortcutDetected() {
        guard window?.isKeyWindow == true, recorder == nil else { return }
        feedback(tr("shortcut.detected", preferences.shortcut.label))
    }

    func windowDidBecomeKey(_ notification: Notification) {
        refresh()
    }

    func windowDidResignKey(_ notification: Notification) {
        stopRecording()
    }

    func windowWillClose(_ notification: Notification) {
        stopRecording()
    }

    private func makeContent() -> NSView {
        recordButton.title = tr("shortcut.change")
        recordButton.bezelStyle = .rounded
        recordButton.target = self
        recordButton.action = #selector(toggleRecording)
        shortcutValue.font = .monospacedSystemFont(ofSize: 15, weight: .semibold)
        shortcutValue.textColor = .labelColor
        shortcutStatus.font = .systemFont(ofSize: 12)
        shortcutStatus.isHidden = true
        shortcutStatus.setAccessibilityIdentifier("shortcutFeedback")

        let reset = button(tr("shortcut.reset"), action: #selector(resetShortcut))
        let controls = NSStackView(views: [shortcutValue, NSView(), reset, recordButton])
        controls.alignment = .centerY
        controls.spacing = 8

        layoutRows.orientation = .vertical
        layoutRows.alignment = .leading
        layoutRows.spacing = 10

        let permissionSection = makePermissionSection()
        switchAfterCorrection.target = self
        switchAfterCorrection.action = #selector(changeSwitchAfterCorrection)
        let keyboardSettings = button(tr("layouts.system"), action: #selector(openKeyboardSettings))
        let shortcutSection = card(tr("shortcut.title"), subtitle: tr("shortcut.help"),
                                   views: [controls, shortcutStatus])
        let customLayouts = button(tr("custom.open"), action: #selector(openCustomLayouts))
        let layoutActions = NSStackView(views: [keyboardSettings, customLayouts])
        layoutActions.spacing = 8
        let layoutsSection = card(tr("layouts.title"), subtitle: tr("layouts.help"),
                                  views: [switchAfterCorrection, layoutRows, layoutActions])
        let contextLabel = NSTextField(labelWithString: tr("context.target"))
        contextLayout.setAccessibilityLabel(tr("context.target"))
        contextLayout.target = self
        contextLayout.action = #selector(changeContextLayout)
        let contextRow = NSStackView(views: [contextLabel, NSView(), contextLayout])
        contextRow.alignment = .centerY
        contextRow.spacing = 10
        contextLayout.widthAnchor.constraint(lessThanOrEqualToConstant: 300).isActive = true
        let contextSection = card(tr("context.title"), subtitle: tr("context.help"), views: [contextRow])

        let loginSection = card(tr("login.title"), views: [loginItem])

        let icon = NSImageView(image: NSApp.applicationIconImage)
        icon.imageScaling = .scaleProportionallyUpOrDown
        icon.widthAnchor.constraint(equalToConstant: 42).isActive = true
        icon.heightAnchor.constraint(equalToConstant: 42).isActive = true
        icon.setAccessibilityElement(false)
        let title = NSTextField(labelWithString: "Rozkladka")
        title.font = .systemFont(ofSize: 27, weight: .bold)
        let header = NSStackView(views: [icon, title])
        header.spacing = 12

        let sections = [permissionSection, shortcutSection, layoutsSection, contextSection, loginSection]
        let stack = vertical([header] + sections, spacing: 16)
        for section in sections {
            section.widthAnchor.constraint(equalTo: stack.widthAnchor).isActive = true
        }
        if let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String {
            let footer = NSTextField(labelWithString: tr("settings.version", version))
            footer.alignment = .center
            footer.font = .systemFont(ofSize: 12)
            footer.textColor = .secondaryLabelColor
            stack.addArrangedSubview(footer)
            footer.widthAnchor.constraint(equalTo: stack.widthAnchor).isActive = true
        }
        let document = FlippedView()
        document.addSubview(stack)
        stack.translatesAutoresizingMaskIntoConstraints = false
        let scroll = NSScrollView()
        scroll.hasVerticalScroller = true
        scroll.autohidesScrollers = true
        scroll.drawsBackground = false
        scroll.documentView = document
        document.translatesAutoresizingMaskIntoConstraints = false
        let fitHeight = document.heightAnchor.constraint(equalTo: stack.heightAnchor, constant: 48)
        fitHeight.priority = .defaultHigh
        NSLayoutConstraint.activate([
            fitHeight,
            document.widthAnchor.constraint(equalTo: scroll.contentView.widthAnchor),
            document.heightAnchor.constraint(greaterThanOrEqualTo: scroll.contentView.heightAnchor),
            document.topAnchor.constraint(equalTo: scroll.contentView.topAnchor),
            document.leadingAnchor.constraint(equalTo: scroll.contentView.leadingAnchor),
            stack.topAnchor.constraint(equalTo: document.topAnchor, constant: 24),
            stack.leadingAnchor.constraint(equalTo: document.leadingAnchor, constant: 24),
            stack.trailingAnchor.constraint(equalTo: document.trailingAnchor, constant: -24),
            stack.bottomAnchor.constraint(lessThanOrEqualTo: document.bottomAnchor, constant: -24)
        ])
        return scroll
    }

    private func makePermissionSection() -> NSView {
        accessIcon.setAccessibilityElement(false)
        accessIcon.symbolConfiguration = .init(pointSize: 15, weight: .semibold)
        accessIcon.widthAnchor.constraint(equalToConstant: 19).isActive = true
        accessIcon.heightAnchor.constraint(equalToConstant: 19).isActive = true
        accessStatus.font = .systemFont(ofSize: 13, weight: .medium)
        accessButton.title = tr("welcome.permission.button")
        accessButton.bezelStyle = .rounded
        accessButton.target = self
        accessButton.action = #selector(openPermissionGuide)
        let row = NSStackView(views: [accessIcon, accessStatus, NSView(), accessButton])
        row.alignment = .centerY
        row.spacing = 8
        return card(tr("accessibility.title"), subtitle: tr("accessibility.help"), views: [row])
    }

    @objc private func openPermissionGuide() {
        requestPermission()
    }

    private func refresh() {
        refreshAccessibility()
        shortcutValue.stringValue = preferences.shortcut.label
        shortcutValue.setAccessibilityLabel(tr("menu.shortcut", preferences.shortcut.label))
        loginItem.refresh()
        switchAfterCorrection.state = preferences.switchAfterCorrection ? .on : .off
        refreshLayouts()
    }

    @objc private func changeSwitchAfterCorrection() {
        preferences.switchAfterCorrection = switchAfterCorrection.state == .on
    }

    @objc private func openCustomLayouts() {
        CustomLayoutEditor.open()
        refreshLayouts()
    }

    private func refreshLayouts() {
        for view in layoutRows.arrangedSubviews {
            layoutRows.removeArrangedSubview(view)
            view.removeFromSuperview()
        }
        let layouts = SystemLayout.enabled()
        populate(contextLayout, with: layouts, automaticTitle: tr("context.automatic"),
                 selected: preferences.contextLayoutID)
        let grouped = Dictionary(grouping: layouts.compactMap { layout in
            layout.language.map { (language: $0, layout: layout) }
        }, by: \.language)
        let locale = Locale(identifier: Bundle.main.preferredLocalizations.first ?? "en")
        let languages = grouped.keys.map { ($0, locale.localizedString(forLanguageCode: $0) ?? $0) }
            .sorted { $0.1.localizedStandardCompare($1.1) == .orderedAscending }

        for (language, name) in languages {
            let label = NSTextField(labelWithString: name)
            label.font = .systemFont(ofSize: 13, weight: .medium)
            let popup = NSPopUpButton()
            popup.identifier = NSUserInterfaceItemIdentifier(language)
            popup.setAccessibilityLabel(name)
            popup.target = self
            popup.action = #selector(changePreferredLayout(_:))
            populate(popup, with: (grouped[language] ?? []).map(\.layout),
                     automaticTitle: tr("layouts.automatic"), selected: preferences.layoutIDs[language])
            let row = NSStackView(views: [label, NSView(), popup])
            row.alignment = .centerY
            row.spacing = 10
            popup.widthAnchor.constraint(lessThanOrEqualToConstant: 300).isActive = true
            layoutRows.addArrangedSubview(row)
            row.widthAnchor.constraint(equalTo: layoutRows.widthAnchor).isActive = true
        }
        if languages.isEmpty {
            layoutRows.addArrangedSubview(NSTextField(wrappingLabelWithString: tr("layouts.empty")))
        }
    }

    private func populate(_ popup: NSPopUpButton, with layouts: [SystemLayout],
                          automaticTitle: String, selected: String?) {
        popup.removeAllItems()
        popup.addItem(withTitle: automaticTitle)
        let nameCounts = Dictionary(grouping: layouts, by: \.name).mapValues(\.count)
        for layout in layouts {
            let title = nameCounts[layout.name] == 1 ? layout.name : "\(layout.name) (\(layout.id))"
            popup.menu?.addItem(withTitle: title, action: nil, keyEquivalent: "").representedObject = layout.id
        }
        if let selected,
           let index = popup.itemArray.firstIndex(where: { ($0.representedObject as? String) == selected }) {
            popup.selectItem(at: index)
        }
    }

    @objc private func changeContextLayout() {
        preferences.contextLayoutID = contextLayout.selectedItem?.representedObject as? String
    }

    @objc private func changePreferredLayout(_ sender: NSPopUpButton) {
        guard let language = sender.identifier?.rawValue else { return }
        preferences.setLayout(sender.selectedItem?.representedObject as? String, for: language)
    }

    @objc private func toggleRecording() {
        guard recorder == nil else {
            stopRecording()
            return
        }
        recordButton.title = tr("shortcut.cancel")
        feedback(tr("shortcut.recording"))
        recorder = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self, self.recorder != nil, event.window === self.window else { return event }
            if event.keyCode == UInt16(kVK_Escape) {
                self.stopRecording()
            } else if !event.isARepeat {
                if let shortcut = Shortcut.recorded(from: event) {
                    if self.saveShortcut(shortcut) {
                        self.stopRecording()
                        self.shortcutValue.stringValue = shortcut.label
                        self.shortcutValue.setAccessibilityLabel(tr("menu.shortcut", shortcut.label))
                    } else {
                        self.feedback(tr("shortcut.conflict", shortcut.label), failed: true)
                    }
                } else {
                    self.feedback(tr("shortcut.modifier"), failed: true)
                }
            }
            return nil
        }
        if recorder == nil {
            stopRecording()
            feedback(tr("shortcut.unavailable"), failed: true)
        }
    }

    private func stopRecording() {
        if let recorder { NSEvent.removeMonitor(recorder) }
        recorder = nil
        recordButton.title = tr("shortcut.change")
        shortcutStatus.isHidden = true
    }

    @objc private func resetShortcut() {
        stopRecording()
        if saveShortcut(.standard) {
            shortcutValue.stringValue = Shortcut.standard.label
            shortcutValue.setAccessibilityLabel(tr("menu.shortcut", Shortcut.standard.label))
        } else {
            feedback(tr("shortcut.conflict", Shortcut.standard.label), failed: true)
        }
    }

    private func feedback(_ message: String, failed: Bool = false) {
        shortcutStatus.stringValue = message
        shortcutStatus.textColor = failed ? .systemRed : .secondaryLabelColor
        shortcutStatus.isHidden = false
        NSAccessibility.post(element: shortcutStatus, notification: .announcementRequested,
                             userInfo: [.announcement: message])
    }

    @objc private func openKeyboardSettings() {
        guard let url = URL(string: "x-apple.systempreferences:com.apple.Keyboard-Settings.extension")
        else { return }
        NSWorkspace.shared.open(url)
    }

    private func button(_ title: String, action: Selector) -> NSButton {
        let button = NSButton(title: title, target: self, action: action)
        button.bezelStyle = .rounded
        return button
    }

    private func vertical(_ views: [NSView], spacing: CGFloat) -> NSStackView {
        let stack = NSStackView(views: views)
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = spacing
        return stack
    }

    private func card(_ heading: String, subtitle: String? = nil, views: [NSView]) -> NSView {
        let title = NSTextField(labelWithString: heading)
        title.font = .systemFont(ofSize: 16, weight: .semibold)
        let help = subtitle.map { NSTextField(wrappingLabelWithString: $0) }
        help?.font = .systemFont(ofSize: 13)
        help?.textColor = .secondaryLabelColor
        let content = vertical([title] + (help.map { [$0] } ?? []) + views, spacing: 10)
        let box = NSBox()
        box.boxType = .custom
        box.titlePosition = .noTitle
        box.cornerRadius = 11
        box.borderColor = .separatorColor
        box.fillColor = .controlBackgroundColor
        box.contentViewMargins = .zero
        guard let container = box.contentView else { return box }
        container.addSubview(content)
        content.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            content.leadingAnchor.constraint(equalTo: container.leadingAnchor, constant: 16),
            content.trailingAnchor.constraint(equalTo: container.trailingAnchor, constant: -16),
            content.topAnchor.constraint(equalTo: container.topAnchor, constant: 14),
            content.bottomAnchor.constraint(equalTo: container.bottomAnchor, constant: -14)
        ])
        help?.widthAnchor.constraint(equalTo: content.widthAnchor).isActive = true
        for view in views where !(view is NSButton) {
            view.widthAnchor.constraint(equalTo: content.widthAnchor).isActive = true
        }
        return box
    }
}

private final class FlippedView: NSView {
    override var isFlipped: Bool { true }
}
