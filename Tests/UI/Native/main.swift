import AppKit
import ApplicationServices
import Carbon
import LayoutCore

@MainActor
final class SmokeTests {
    struct Test {
        enum Field { case text, search, editor, secure, readOnly }

        let name: String
        let field: Field
        let input: String
        let expected: String
        var position = 0
        var length = 0
    }

    private let app = NSApplication.shared
    private let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 540, height: 240),
                                  styleMask: [.titled, .closable], backing: .buffered, defer: false)
    private let tests: [Test] = [
        .init(name: "Text field, caret in the middle", field: .text,
              input: "ghbdsn cdsn", expected: "привіт світ", position: 3),
        .init(name: "Text field, partial selection", field: .text,
              input: "ghbdsn cdsn", expected: "привіт cdsn", length: 6),
        .init(name: "Text field, second identical word", field: .text,
              input: "ghbdsn ghbdsn", expected: "ghbdsn привіт", position: 7, length: 6),
        .init(name: "Text field, selection after emoji", field: .text,
              input: "👩🏽‍💻 ghbdsn 🌍", expected: "👩🏽‍💻 привіт 🌍", position: 8, length: 6),
        .init(name: "Search field, mixed case", field: .search,
              input: "GhBdsn", expected: "ПрИвіт"),
        .init(name: "Text view, blank line and emoji", field: .editor,
              input: "ghbdsn\n\ncdsn 🌍", expected: "привіт\n\nсвіт 🌍"),
        .init(name: "Text view, selection across a newline", field: .editor,
              input: "x ghbdsn\ncdsn x", expected: "x привіт\nсвіт x", position: 2, length: 11),
        .init(name: "Text view, tabs and final newline", field: .editor,
              input: "  ghbdsn\tcdsn\n", expected: "  привіт\tсвіт\n"),
        .init(name: "Text view, long text", field: .editor,
              input: String(repeating: "ghbdsn 🌍\n", count: 128),
              expected: String(repeating: "привіт 🌍\n", count: 128)),
        .init(name: "Empty field", field: .text, input: "", expected: ""),
        .init(name: "Whitespace only", field: .editor, input: " \t\n ", expected: " \t\n "),
        .init(name: "Emoji and unmapped text", field: .text, input: "🌍 привіт", expected: "🌍 привіт"),
        .init(name: "Password field", field: .secure, input: "ghbdsn", expected: "ghbdsn", length: 6),
        .init(name: "Read-only text view", field: .readOnly, input: "ghbdsn", expected: "ghbdsn", length: 6)
    ]

    func run() async -> Int32 {
        guard NSWorkspace.shared.frontmostApplication != nil else {
            return blocked("no active macOS desktop session")
        }
        guard CGPreflightPostEventAccess() else {
            return blocked("the terminal runner cannot post keyboard events")
        }
        guard NSRunningApplication.runningApplications(withBundleIdentifier: "org.rozkladka.Rozkladka")
            .count == 1 else { return blocked("launch one trusted Rozkladka app") }

        let enabled = SystemLayout.enabled()
        guard enabled.count == 2,
              let source = enabled.first(where: { ["com.apple.keylayout.ABC", "com.apple.keylayout.US"].contains($0.id) }),
              let target = enabled.first(where: { $0.id == "com.apple.keylayout.Ukrainian-PC" }),
              let original = SystemLayout.current() else {
            return blocked("enable only ABC or U.S. and Ukrainian – PC for the automated run")
        }
        defer {
            _ = original.select()
            window.close()
        }

        app.setActivationPolicy(.regular)
        window.title = "Rozkladka UI smoke tests"
        window.center()
        window.makeKeyAndOrderFront(nil)
        app.activate(ignoringOtherApps: true)

        var failures = 0
        for test in tests {
            let frame = NSRect(x: 16, y: 16, width: 500, height: 200)
            let selection = NSRange(location: test.position, length: test.length)
            let field: NSView
            let read: () -> String
            let setSelection: () -> Void
            switch test.field {
            case .editor, .readOnly:
                let view = NSTextView(frame: frame)
                view.isRichText = false
                view.isEditable = test.field == .editor
                view.string = test.input
                field = view
                read = { view.string }
                setSelection = { view.setSelectedRange(selection) }
            case .text, .search, .secure:
                let input: NSTextField
                switch test.field {
                case .search: input = NSSearchField(frame: frame)
                case .secure: input = NSSecureTextField(frame: frame)
                default: input = NSTextField(frame: frame)
                }
                input.frame.size.height = 28
                input.stringValue = test.input
                field = input
                read = { input.currentEditor()?.string ?? input.stringValue }
                setSelection = { input.currentEditor()?.selectedRange = selection }
            }

            window.contentView?.subviews = [field]
            guard window.makeFirstResponder(field), source.select() == noErr else {
                return blocked("could not focus the fixture or select the source layout")
            }
            setSelection()
            try? await Task.sleep(for: .milliseconds(150))
            guard app.isActive, SystemLayout.current()?.id == source.id,
                  sendShortcut() else {
                return blocked("fixture lost focus, input source did not switch, or shortcut could not be posted")
            }

            let clock = ContinuousClock()
            let deadline = clock.now + .seconds(2)
            repeat {
                try? await Task.sleep(for: .milliseconds(40))
            } while clock.now < deadline && (test.input == test.expected || read() != test.expected)
            let actual = read()
            let layoutOK = test.input != test.expected ||
                SystemLayout.current()?.id == source.id
            if actual == test.expected && layoutOK {
                print("PASS \(test.name)")
            } else {
                failures += 1
                print("FAIL \(test.name): expected \(test.expected.debugDescription), got \(actual.debugDescription)")
            }

            // Positive control: missing Accessibility or a mismatched shortcut
            // would otherwise make every no-mutation scenario a false positive.
            if test.name == tests[0].name && actual != test.expected {
                return blocked("positive control failed. Check Rozkladka Accessibility and the default shortcut.")
            }
        }
        print("Native UI suite: \(tests.count - failures) passed, \(failures) failed (target \(target.name))")
        return failures == 0 ? 0 : 1
    }

    private func sendShortcut() -> Bool {
        guard let source = CGEventSource(stateID: .privateState),
              let down = CGEvent(keyboardEventSource: source, virtualKey: CGKeyCode(kVK_ANSI_R), keyDown: true),
              let up = CGEvent(keyboardEventSource: source, virtualKey: CGKeyCode(kVK_ANSI_R), keyDown: false)
        else { return false }
        down.flags = [.maskControl, .maskCommand]
        up.flags = [.maskControl, .maskCommand]
        down.post(tap: .cgSessionEventTap)
        up.post(tap: .cgSessionEventTap)
        return true
    }

    private func blocked(_ reason: String) -> Int32 {
        print("BLOCKED: \(reason)")
        return 2
    }
}

let tests = SmokeTests()
Task { @MainActor in
    exit(await tests.run())
}
NSApplication.shared.run()
