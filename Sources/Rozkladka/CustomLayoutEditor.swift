import AppKit
import LayoutCore

@MainActor
enum CustomLayoutEditor {
    static func open() {
        let saved = CustomLayoutStore.installed()
        let bases = SystemLayout.enabled()
        let choices = saved + bases.map { CustomLayout(base: $0) }
        guard !choices.isEmpty else { return }

        let picker = NSPopUpButton(frame: NSRect(x: 0, y: 0, width: 335, height: 28))
        picker.setAccessibilityLabel(tr("custom.title"))
        for (index, choice) in choices.enumerated() {
            let item = NSMenuItem(title: index < saved.count ? choice.name : tr("custom.from", bases[index - saved.count].name),
                                  action: nil, keyEquivalent: "")
            picker.menu?.addItem(item)
        }
        picker.selectItem(at: 0)
        let choose = NSAlert()
        choose.messageText = tr("custom.title")
        choose.informativeText = tr("custom.choose")
        choose.accessoryView = picker
        choose.addButton(withTitle: tr("custom.edit"))
        choose.addButton(withTitle: tr("shortcut.cancel"))
        guard choose.runModal() == .alertFirstButtonReturn,
              choices.indices.contains(picker.indexOfSelectedItem) else { return }
        edit(choices[picker.indexOfSelectedItem])
    }

    private static func edit(_ original: CustomLayout) {
        var layout = original
        let name = NSTextField(string: layout.name)
        name.setAccessibilityLabel(tr("custom.name"))
        let reference = SystemLayout.installedLayout(id: "com.apple.keylayout.ABC")
        let labels = [tr("custom.normal"), "Shift", "Option", "Option + Shift"]
        let keys = CustomLayout.keys
        let fields = keys.map { key -> [NSTextField] in
            let keyName = label(for: key, reference: reference)
            return CustomLayout.layers.indices.map { index in
                let field = NSTextField(string: layout.outputs[index][key] ?? "")
                field.font = .systemFont(ofSize: 14)
                field.alignment = .center
                field.setAccessibilityLabel("\(keyName) · \(labels[index])")
                return field
            }
        }

        let header = [tr("custom.key")] + labels
        let rows = [header.map { NSTextField(labelWithString: $0) }]
            + zip(keys, fields).map { key, values in
                [NSTextField(labelWithString: label(for: key, reference: reference))] + values
            }
        let grid = NSGridView(views: rows)
        grid.columnSpacing = 10
        grid.rowSpacing = 6
        grid.xPlacement = .fill
        grid.yPlacement = .center
        for index in 0..<grid.numberOfColumns {
            grid.column(at: index).width = index == 0 ? 105 : 110
        }
        for index in 0..<grid.numberOfRows {
            grid.row(at: index).height = 25
        }

        let accessory = NSView(frame: NSRect(x: 0, y: 0, width: 625, height: 349))
        name.frame = NSRect(x: 0, y: 316, width: 625, height: 24)
        accessory.addSubview(name)
        let scroll = NSScrollView(frame: NSRect(x: 0, y: 0, width: 625, height: 305))
        scroll.hasVerticalScroller = true
        scroll.autohidesScrollers = false
        scroll.borderType = .bezelBorder
        let document = TopAlignedView(frame: NSRect(x: 0, y: 0, width: 600, height: CGFloat(rows.count * 31 + 16)))
        grid.frame = NSRect(x: 10, y: 8, width: 585, height: CGFloat(rows.count * 31 - 6))
        document.addSubview(grid)
        scroll.documentView = document
        accessory.addSubview(scroll)

        let editor = NSAlert()
        editor.messageText = tr("custom.edit")
        editor.informativeText = tr("custom.editHelp")
        editor.accessoryView = accessory
        editor.addButton(withTitle: tr("custom.save"))
        editor.addButton(withTitle: tr("shortcut.cancel"))
        while editor.runModal() == .alertFirstButtonReturn {
            layout.name = name.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
            for (row, key) in keys.enumerated() {
                for (column, field) in fields[row].enumerated() {
                    let output = field.stringValue
                    layout.outputs[column][key] = output.isEmpty ? nil : output
                }
            }
            do {
                let registered = try CustomLayoutStore.save(layout)
                let result = NSAlert()
                result.messageText = tr("custom.saved", layout.name)
                result.informativeText = tr(registered ? "custom.enableHelp" : "custom.reloadHelp")
                result.addButton(withTitle: tr("custom.keyboardSettings"))
                result.addButton(withTitle: tr("welcome.done"))
                if result.runModal() == .alertFirstButtonReturn,
                   let url = URL(string: "x-apple.systempreferences:com.apple.Keyboard-Settings.extension") {
                    NSWorkspace.shared.open(url)
                }
                return
            } catch {
                let failure = NSAlert(error: error)
                failure.runModal()
            }
        }
    }

    private static func label(for key: UInt16, reference: KeyboardLayout?) -> String {
        if key == 49 { return tr("custom.space") }
        return reference?.character(for: .init(key: key, modifiers: 0))
            .map { String($0).uppercased() } ?? tr("shortcut.keyCode", Int(key))
    }
}

private final class TopAlignedView: NSView {
    override var isFlipped: Bool { true }
}
