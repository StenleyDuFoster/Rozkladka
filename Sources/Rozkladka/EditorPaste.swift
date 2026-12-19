import AppKit
import Carbon
import CoreGraphics

@MainActor
enum EditorPaste {
    /// Posts only to the editor that supplied the verified selection.
    static func send(_ key: Int, flags: CGEventFlags, to pid: pid_t, repeats: Int = 1) -> Bool {
        guard CGPreflightPostEventAccess(),
              let down = CGEvent(keyboardEventSource: nil, virtualKey: CGKeyCode(key), keyDown: true),
              let up = CGEvent(keyboardEventSource: nil, virtualKey: CGKeyCode(key), keyDown: false)
        else { return false }
        down.flags = flags
        up.flags = flags
        for _ in 0..<repeats {
            down.postToPid(pid)
            up.postToPid(pid)
        }
        return true
    }

    static func paste(_ text: String, to pid: pid_t, selectionIsCurrent: () -> Bool,
                      didReplace: () -> Bool) async throws {
        guard CGPreflightPostEventAccess() else { throw FocusedText.Failure.replacement }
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
        guard send(kVK_ANSI_V, flags: .maskCommand, to: pid) else {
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
