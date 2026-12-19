import AppKit
import ServiceManagement

@MainActor
final class LoginItemControl: NSStackView {
    private let toggle = NSButton(checkboxWithTitle: tr("login.toggle"), target: nil, action: nil)
    private let note = NSTextField(wrappingLabelWithString: "")
    private let settingsButton = NSButton(title: tr("login.settings"), target: nil, action: nil)

    override init(frame: NSRect) {
        super.init(frame: frame)
        orientation = .vertical
        alignment = .leading
        spacing = 7
        note.font = .systemFont(ofSize: 12)
        note.textColor = .secondaryLabelColor
        toggle.target = self
        toggle.action = #selector(updateLoginItem)
        settingsButton.target = self
        settingsButton.action = #selector(openLoginSettings)
        [toggle, note, settingsButton].forEach(addArrangedSubview)
        note.widthAnchor.constraint(equalTo: widthAnchor).isActive = true
        refresh()
    }

    required init?(coder: NSCoder) { nil }

    func refresh() {
        let status = SMAppService.mainApp.status
        toggle.state = status == .enabled || status == .requiresApproval ? .on : .off
        settingsButton.isHidden = status != .requiresApproval
        note.stringValue = status == .requiresApproval ? tr("login.approval") : tr("login.help")
    }

    @objc private func updateLoginItem() {
        do {
            if toggle.state == .on {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
            refresh()
        } catch {
            refresh()
            if SMAppService.mainApp.status != .requiresApproval {
                note.stringValue = tr("login.error")
            }
        }
    }

    @objc private func openLoginSettings() {
        SMAppService.openSystemSettingsLoginItems()
    }
}
