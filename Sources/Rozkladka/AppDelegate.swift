import AppKit
@preconcurrency import ApplicationServices
import Carbon
import LayoutCore

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    static var current: AppDelegate? { NSApp.delegate as? AppDelegate }

    let hotKey = GlobalHotKey()
    private let preferences = Preferences()
    private lazy var settings = SettingsWindow(
        preferences: preferences,
        saveShortcut: { [weak self] shortcut in self?.applyShortcut(shortcut) ?? false },
        requestPermission: { [weak self] in self?.requestPermission() }
    )
    private lazy var onboarding = OnboardingWindow(
        completed: { [weak self] in self?.preferences.didFinishOnboarding = true },
        requestPermission: { [weak self] in self?.requestPermission() },
        openSettings: { [weak self] in self?.openSettings() }
    )
    private lazy var accessibilityGuide = AccessibilityGuide { [weak self] in
        guard let self else { return }
        self.report(tr("status.permission"), failed: false)
        self.settings.refreshAccessibility()
    }
    private var hotKeyStatus: OSStatus = noErr
    private var statusItem: NSStatusItem?
    private var message = ""
    private var isFixing = false
    private var chosenLayoutID: String?
    private var openedForService = false
    private var backgroundLaunch = false

    func applicationWillFinishLaunching(_ notification: Notification) {
        backgroundLaunch = Self.isBackgroundLaunch
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        if let identifier = Bundle.main.bundleIdentifier,
           NSRunningApplication.runningApplications(withBundleIdentifier: identifier)
            .contains(where: { $0.processIdentifier != ProcessInfo.processInfo.processIdentifier }) {
            NSApp.terminate(nil)
            return
        }
        NSApp.servicesProvider = self
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        item.button?.image = NSImage(systemSymbolName: "keyboard", accessibilityDescription: "Rozkladka")
        item.button?.setAccessibilityLabel("Rozkladka")
        let menu = NSMenu()
        menu.delegate = self
        item.menu = menu
        statusItem = item
        registerShortcut()
        guard !backgroundLaunch, !Self.isBackgroundLaunch else { return }
        DispatchQueue.main.async { [weak self] in
            guard let self, !self.openedForService else { return }
            self.openMainWindow()
        }
    }

    private static var isBackgroundLaunch: Bool {
        guard let event = NSAppleEventManager.shared().currentAppleEvent,
              event.eventID == kAEOpenApplication else { return false }
        let reason = event.paramDescriptor(forKeyword: keyAEPropData)?.enumCodeValue
        return reason == keyAELaunchedAsLogInItem || reason == keyAELaunchedAsServiceItem
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        openMainWindow()
        return false
    }

    private func openMainWindow() {
        if preferences.didFinishOnboarding {
            settings.open()
        } else {
            openOnboarding()
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        hotKey.unregister()
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        menu.addItem(NSMenuItem(title: tr("menu.shortcut", preferences.shortcut.label),
                                action: nil, keyEquivalent: ""))
        menu.addItem(NSMenuItem(title: message, action: nil, keyEquivalent: ""))
        menu.addItem(.separator())
        addItem(tr("menu.settings"), action: #selector(openSettings), to: menu, equivalent: ",")
        addItem(tr("menu.welcome"), action: #selector(openOnboarding), to: menu)
        if !AXIsProcessTrusted() {
            addItem(tr("menu.permission"), action: #selector(requestPermission), to: menu)
        }
        if hotKeyStatus != noErr {
            addItem(tr("menu.retry"), action: #selector(registerShortcut), to: menu)
        }
        menu.addItem(.separator())
        addItem(tr("menu.quit"), action: #selector(terminate), to: menu, equivalent: "q")
    }

    func fixText() async {
        guard !isFixing else { return }
        if NSApp.isActive {
            settings.showShortcutDetected()
            return
        }
        isFixing = true
        defer { isFixing = false }

        do {
            let field = try await FocusedText.capture()
            guard let choice = try correction(for: field.text) else { return }
            try await field.replace(with: choice.text)
            finishCorrection(to: choice.layout)
        } catch {
            report(error.localizedDescription)
        }
    }

    // macOS supplies a separate pasteboard for this Service invocation.
    @objc(fixSelection:userData:error:)
    func fixSelection(_ pasteboard: NSPasteboard, userData: String?,
                      error: AutoreleasingUnsafeMutablePointer<NSString?>) {
        openedForService = true
        guard !isFixing else {
            error.pointee = tr("error.busy") as NSString
            return
        }
        guard let text = pasteboard.string(forType: .string), !text.isEmpty else {
            error.pointee = tr("error.noText") as NSString
            return
        }
        isFixing = true
        defer { isFixing = false }

        do {
            guard let choice = try correction(for: text, service: true) else {
                pasteboard.clearContents()
                return
            }
            pasteboard.clearContents()
            guard pasteboard.setString(choice.text, forType: .string) else {
                throw CorrectionFailure.result
            }
            finishCorrection(to: choice.layout)
        } catch let failure {
            error.pointee = failure.localizedDescription as NSString
        }
    }

    private struct Choice {
        let layout: SystemLayout
        let text: String
    }

    private enum CorrectionFailure: LocalizedError {
        case source, noTargets, noConversion, sourceChanged, result

        var errorDescription: String? {
            switch self {
            case .source: tr("error.source")
            case .noTargets: tr("error.noTargets")
            case .noConversion: tr("error.noConversion")
            case .sourceChanged: tr("error.sourceChanged")
            case .result: tr("error.result")
            }
        }
    }

    private func correction(for text: String, service: Bool = false) throws -> Choice? {
        guard let source = SystemLayout.current() else { throw CorrectionFailure.source }
        let enabled = SystemLayout.enabled()
        let targets: [SystemLayout]
        if service, let contextID = preferences.contextLayoutID, contextID != source.id,
           let contextLayout = enabled.first(where: { $0.id == contextID }) {
            targets = [contextLayout]
        } else {
            targets = PreferredLayouts.targets(enabled, excluding: source.id,
                                               preferences: preferences.layoutIDs,
                                               id: \.id, language: \.language)
        }
        guard !targets.isEmpty else { throw CorrectionFailure.noTargets }
        let choices = targets.compactMap { target -> Choice? in
            guard let converted = try? source.layout.convert(text, to: target.layout),
                  converted != text else { return nil }
            return Choice(layout: target, text: converted)
        }
        guard !choices.isEmpty else { throw CorrectionFailure.noConversion }
        guard let choice = choose(from: choices, showMenu: targets.count > 1) else { return nil }
        guard SystemLayout.current()?.id == source.id else { throw CorrectionFailure.sourceChanged }
        return choice
    }

    private func choose(from choices: [Choice], showMenu: Bool) -> Choice? {
        if !showMenu { return choices.first }
        chosenLayoutID = nil
        let menu = NSMenu(title: tr("menu.convert"))
        for choice in choices {
            let firstLine = choice.text.prefix { !$0.isNewline }
            let preview = String(firstLine.prefix(32))
            let ellipsis = preview.count < choice.text.count ? "…" : ""
            let item = addItem("\(choice.layout.name) — \(preview)\(ellipsis)",
                               action: #selector(pickLayout(_:)), to: menu)
            item.representedObject = choice.layout.id
        }
        menu.popUp(positioning: nil, at: NSEvent.mouseLocation, in: nil)
        return choices.first { $0.layout.id == chosenLayoutID }
    }

    private func finishCorrection(to layout: SystemLayout) {
        guard preferences.switchAfterCorrection else {
            report(tr("status.corrected"), failed: false)
            return
        }
        if layout.select() == noErr {
            report(tr("status.converted", layout.name), failed: false)
        } else {
            report(tr("status.switchFailed", layout.name))
        }
    }

    @objc private func pickLayout(_ sender: NSMenuItem) {
        chosenLayoutID = sender.representedObject as? String
    }

    @objc private func openSettings() {
        settings.open()
    }

    @objc private func openOnboarding() {
        onboarding.open(shortcut: preferences.shortcut)
    }

    @objc private func registerShortcut() {
        hotKeyStatus = hotKey.register(preferences.shortcut)
        if hotKeyStatus != noErr {
            report(tr("error.register", preferences.shortcut.label))
        } else {
            report(tr("status.ready"), failed: false)
        }
    }

    private func applyShortcut(_ shortcut: Shortcut) -> Bool {
        guard hotKey.register(shortcut) == noErr else { return false }
        preferences.shortcut = shortcut
        hotKeyStatus = noErr
        report(tr("status.ready"), failed: false)
        return true
    }

    @objc private func requestPermission() {
        accessibilityGuide.open()
    }

    @objc private func terminate() {
        NSApp.terminate(nil)
    }

    @discardableResult
    private func addItem(_ title: String, action: Selector, to menu: NSMenu,
                         equivalent: String = "") -> NSMenuItem {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: equivalent)
        item.target = self
        menu.addItem(item)
        return item
    }

    private func report(_ message: String, failed: Bool = true) {
        self.message = message
        statusItem?.button?.toolTip = "Rozkladka — \(message)"
        if failed {
            NSSound.beep()
            if let button = statusItem?.button {
                NSAccessibility.post(element: button, notification: .announcementRequested,
                                     userInfo: [.announcement: message, .priority: NSAccessibilityPriorityLevel.medium.rawValue])
            }
        }
    }
}
