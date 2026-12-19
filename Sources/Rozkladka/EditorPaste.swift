import AppKit
import Carbon
import CoreGraphics

@MainActor
enum EditorPaste {
    static func waitForModifierRelease(while selectionIsCurrent: () -> Bool) async throws {
        let modifiers: CGEventFlags = [.maskCommand, .maskControl, .maskAlternate, .maskShift]
        let clock = ContinuousClock()
        let deadline = clock.now + .seconds(1)
        while !CGEventSource.flagsState(.hidSystemState).intersection(modifiers).isEmpty {
            guard selectionIsCurrent() else { throw FocusedText.Failure.selectionChanged }
            guard clock.now < deadline else { throw FocusedText.Failure.modifiersHeld }
            try await Task.sleep(for: .milliseconds(25))
        }
    }

    static func sendCommand(_ key: Int, to pid: pid_t) -> Bool {
        guard NSWorkspace.shared.frontmostApplication?.processIdentifier == pid,
              CGPreflightPostEventAccess(), !IsSecureEventInputEnabled(),
              let source = CGEventSource(stateID: .privateState),
              let commandDown = CGEvent(keyboardEventSource: source, virtualKey: CGKeyCode(kVK_Command), keyDown: true),
              let commandUp = CGEvent(keyboardEventSource: source, virtualKey: CGKeyCode(kVK_Command), keyDown: false),
              let down = CGEvent(keyboardEventSource: source, virtualKey: CGKeyCode(key), keyDown: true),
              let up = CGEvent(keyboardEventSource: source, virtualKey: CGKeyCode(key), keyDown: false)
        else { return false }

        // Chromium tracks the command transition as well as the flags on the key press.
        commandDown.type = .flagsChanged
        commandUp.type = .flagsChanged
        commandDown.flags = .maskCommand
        down.flags = .maskCommand
        up.flags = .maskCommand
        commandUp.flags = []
        [commandDown, down, up, commandUp].forEach { $0.post(tap: .cgSessionEventTap) }
        return true
    }

    static func paste(_ text: String, to pid: pid_t, selectionIsCurrent: () -> Bool,
                      didReplace: () -> Bool) async throws {
        guard CGPreflightPostEventAccess() else { throw FocusedText.Failure.replacement }
        try await waitForModifierRelease(while: selectionIsCurrent)
        let board = NSPasteboard.general
        let previousCount = board.changeCount
        let previousItems = try (board.pasteboardItems ?? []).map { item in
            let snapshot = NSPasteboardItem()
            for type in item.types {
                guard let data = item.data(forType: type), snapshot.setData(data, forType: type)
                else { throw FocusedText.Failure.clipboard }
            }
            return snapshot
        }
        guard board.changeCount == previousCount, selectionIsCurrent() else {
            throw FocusedText.Failure.selectionChanged
        }
        let item = NSPasteboardItem()
        guard item.setString(text, forType: .string) else { throw FocusedText.Failure.clipboard }

        var ownedChangeCount = board.clearContents()
        defer {
            // Keep any clipboard content the user copied while the editor was pasting.
            if board.changeCount == ownedChangeCount {
                board.clearContents()
                if !previousItems.isEmpty { board.writeObjects(previousItems) }
            }
        }
        let wrote = board.writeObjects([item])
        ownedChangeCount = board.changeCount
        guard wrote else { throw FocusedText.Failure.clipboard }
        guard selectionIsCurrent(), board.changeCount == ownedChangeCount else {
            throw FocusedText.Failure.selectionChanged
        }
        guard sendCommand(kVK_ANSI_V, to: pid) else {
            throw FocusedText.Failure.replacement
        }

        let clock = ContinuousClock()
        let deadline = clock.now + .seconds(1)
        while clock.now < deadline {
            if didReplace() { return }
            try await Task.sleep(for: .milliseconds(35))
        }
        throw FocusedText.Failure.unconfirmed
    }
}
