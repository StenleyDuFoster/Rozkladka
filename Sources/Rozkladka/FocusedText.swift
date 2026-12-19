import AppKit
import ApplicationServices
import Carbon
import LayoutCore

@MainActor
struct FocusedText {
    enum Failure: LocalizedError {
        case permission, unsupported, noText, selectionChanged, replacement, clipboard, unconfirmed

        var errorDescription: String? {
            switch self {
            case .permission: tr("error.permission")
            case .unsupported: tr("error.unsupported")
            case .noText: tr("error.noText")
            case .selectionChanged: tr("error.selectionChanged")
            case .replacement: tr("error.replacement")
            case .clipboard: tr("error.clipboard")
            case .unconfirmed: tr("error.unconfirmed")
            }
        }
    }

    private let element: AXUIElement
    private let pid: pid_t
    private let originalSelection: CFRange
    private let range: CFRange
    let text: String
    private let trailingWhitespace: String

    static func capture() async throws -> Self {
        guard AXIsProcessTrusted() else { throw Failure.permission }
        guard let pid = NSWorkspace.shared.frontmostApplication?.processIdentifier else {
            throw Failure.unsupported
        }
        let (element, selection) = try await editableSelection(for: pid)

        if selection.length > 0 {
            guard !hasMultipleSelections(element) else { throw Failure.unsupported }
            guard let text = selectionText(of: element, range: selection),
                  text.utf16.count == selection.length else { throw Failure.unsupported }
            return Self(element: element, pid: pid, originalSelection: selection,
                        range: selection, text: text, trailingWhitespace: "")
        }

        let start = max(0, selection.location - 2048)
        let prefixRange = CFRange(location: start, length: selection.location - start)
        guard let prefix = string(in: prefixRange, of: element) else { throw Failure.unsupported }
        guard let word = TextRange.previousToken(in: prefix, truncated: start > 0),
              let text = substring(prefix, range: CFRange(location: word.location, length: word.length))
        else { throw Failure.noText }

        let suffixStart = word.location + word.length
        let suffixRange = CFRange(location: suffixStart, length: prefix.utf16.count - suffixStart)
        let suffix = substring(prefix, range: suffixRange) ?? ""
        return Self(element: element, pid: pid, originalSelection: selection,
                    range: CFRange(location: start + word.location, length: word.length),
                    text: text, trailingWhitespace: suffix)
    }

    func replace(with replacement: String) async throws {
        guard isStillFocused(), !Self.hasMultipleSelections(element),
              Self.sameRange(Self.selectedRange(of: element), originalSelection)
        else { throw Failure.selectionChanged }

        let fromCaret = originalSelection.length == 0
        var target = range
        var expected = text
        var output = replacement
        if fromCaret {
            let extended = text + trailingWhitespace
            let fullRange = CFRange(location: range.location, length: extended.utf16.count)
            guard Self.string(in: fullRange, of: element) == extended else { throw Failure.selectionChanged }
            let canSetRange = Self.settable(element, kAXSelectedTextRangeAttribute)
            if canSetRange && Self.select(range, in: element) {
                guard try await waitForSelection(range, text: text) else { throw Failure.replacement }
            } else {
                // In editors without a writable range, select the exact text back to the caret.
                // Confirm the resulting range and text before sending any replacement.
                target = fullRange
                expected = extended
                output += trailingWhitespace
                guard supportsKeyEventReplacement, isStillFocused(),
                      Self.sameRange(Self.selectedRange(of: element), originalSelection),
                      extended.count <= 256,
                      EditorPaste.send(kVK_LeftArrow, flags: .maskShift, to: pid, repeats: extended.count),
                      try await waitForSelection(target, text: expected) else { throw Failure.replacement }
            }
        }

        guard hasSelection(target, text: expected) else { throw Failure.selectionChanged }
        do {
            if Self.settable(element, kAXSelectedTextAttribute) {
                let status = AXUIElementSetAttributeValue(element, kAXSelectedTextAttribute as CFString,
                                                          output as CFString)
                if status == .success {
                    if fromCaret, isStillFocused() {
                        let caret = originalSelection.location - target.length + output.utf16.count
                        _ = Self.select(CFRange(location: caret, length: 0), in: element)
                    }
                    return
                }
                guard status == .attributeUnsupported || status == .notImplemented
                else { throw Failure.replacement }
            }

            // Read-only surfaces can expose a text selection too. Require an
            // editable value or the known Codex web composer compatibility path.
            guard supportsKeyEventReplacement else { throw Failure.unsupported }
            if fromCaret, target.length == range.length, !trailingWhitespace.isEmpty {
                target.length += trailingWhitespace.utf16.count
                expected += trailingWhitespace
                output += trailingWhitespace
                guard Self.select(target, in: element),
                      try await waitForSelection(target, text: expected) else { throw Failure.replacement }
            }
            let insertedRange = CFRange(location: target.location, length: output.utf16.count)
            try await EditorPaste.paste(output, to: pid,
                                       selectionIsCurrent: { hasSelection(target, text: expected) },
                                       didReplace: {
                isStillFocused() && !Self.sameRange(Self.selectedRange(of: element), target)
                    && Self.string(in: insertedRange, of: element) == output
            })
        } catch {
            if fromCaret, hasSelection(target, text: expected) {
                _ = Self.select(originalSelection, in: element)
            }
            throw error
        }
    }

    private var supportsKeyEventReplacement: Bool {
        guard !IsSecureEventInputEnabled() else { return false }
        return Self.settable(element, kAXValueAttribute)
            || NSRunningApplication(processIdentifier: pid)?.bundleIdentifier == "com.openai.codex"
    }

    private func waitForSelection(_ target: CFRange, text: String) async throws -> Bool {
        for _ in 0..<8 {
            guard isStillFocused() else { return false }
            if hasSelection(target, text: text) { return true }
            try await Task.sleep(for: .milliseconds(25))
        }
        return false
    }

    private func hasSelection(_ target: CFRange, text: String) -> Bool {
        isStillFocused() && !Self.hasMultipleSelections(element)
            && Self.sameRange(Self.selectedRange(of: element), target)
            && Self.selectionText(of: element, range: target) == text
    }

    private static func selectionText(of element: AXUIElement, range: CFRange) -> String? {
        if let text = attribute(element, kAXSelectedTextAttribute) as? String,
           text.utf16.count == range.length { return text }
        return string(in: range, of: element)
    }

    private func isStillFocused() -> Bool {
        guard NSWorkspace.shared.frontmostApplication?.processIdentifier == pid,
              let focused = Self.focusedElement(in: AXUIElementCreateApplication(pid)) else { return false }
        return CFEqual(focused, element)
    }

    private static func editableSelection(for pid: pid_t) async throws -> (AXUIElement, CFRange) {
        let app = AXUIElementCreateApplication(pid)
        if let selection = currentEditableSelection(in: app) { return selection }

        // Electron may expose its web accessibility tree only after an assistive app requests it.
        guard AXUIElementSetAttributeValue(app, "AXManualAccessibility" as CFString,
                                           true as CFTypeRef) == .success else { throw Failure.unsupported }
        for _ in 0..<12 {
            try await Task.sleep(for: .milliseconds(30))
            guard NSWorkspace.shared.frontmostApplication?.processIdentifier == pid
            else { throw Failure.selectionChanged }
            if let selection = currentEditableSelection(in: app) { return selection }
        }
        throw Failure.unsupported
    }

    private static func currentEditableSelection(in app: AXUIElement) -> (AXUIElement, CFRange)? {
        guard let element = focusedElement(in: app),
              let role = attribute(element, kAXRoleAttribute) as? String,
              role == kAXTextFieldRole || role == kAXTextAreaRole,
              (attribute(element, kAXSubroleAttribute) as? String) != kAXSecureTextFieldSubrole,
              let range = selectedRange(of: element) else { return nil }
        return (element, range)
    }

    private static func focusedElement(in app: AXUIElement) -> AXUIElement? {
        AXUIElementSetMessagingTimeout(app, 0.3)
        guard let value = attribute(app, kAXFocusedUIElementAttribute),
              CFGetTypeID(value) == AXUIElementGetTypeID() else { return nil }
        return (value as! AXUIElement)
    }

    private static func attribute(_ element: AXUIElement, _ key: String) -> CFTypeRef? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, key as CFString, &value) == .success
        else { return nil }
        return value
    }

    private static func settable(_ element: AXUIElement, _ key: String) -> Bool {
        var writable: DarwinBoolean = false
        return AXUIElementIsAttributeSettable(element, key as CFString, &writable) == .success
            && writable.boolValue
    }

    private static func hasMultipleSelections(_ element: AXUIElement) -> Bool {
        ((attribute(element, kAXSelectedTextRangesAttribute) as? [Any])?.count ?? 0) > 1
    }

    private static func selectedRange(of element: AXUIElement) -> CFRange? {
        guard let raw = attribute(element, kAXSelectedTextRangeAttribute),
              CFGetTypeID(raw) == AXValueGetTypeID() else { return nil }
        var range = CFRange()
        let value = raw as! AXValue
        guard AXValueGetValue(value, .cfRange, &range), range.location >= 0, range.length >= 0,
              range.length <= Int.max - range.location else { return nil }
        return range
    }

    private static func select(_ range: CFRange, in element: AXUIElement) -> Bool {
        var range = range
        guard let value = AXValueCreate(.cfRange, &range) else { return false }
        return AXUIElementSetAttributeValue(element, kAXSelectedTextRangeAttribute as CFString,
                                            value) == .success
    }

    private static func sameRange(_ lhs: CFRange?, _ rhs: CFRange) -> Bool {
        lhs?.location == rhs.location && lhs?.length == rhs.length
    }

    private static func string(in range: CFRange, of element: AXUIElement) -> String? {
        if range.length == 0 { return "" }
        var requested = range
        if let parameter = AXValueCreate(.cfRange, &requested) {
            var value: CFTypeRef?
            if AXUIElementCopyParameterizedAttributeValue(
                element, kAXStringForRangeParameterizedAttribute as CFString, parameter, &value
            ) == .success, let text = value as? String, text.utf16.count == range.length {
                return text
            }
            if AXUIElementCopyParameterizedAttributeValue(
                element, kAXAttributedStringForRangeParameterizedAttribute as CFString, parameter, &value
            ) == .success, let text = (value as? NSAttributedString)?.string, text.utf16.count == range.length {
                return text
            }
        }
        // Some standard fields expose their value but do not implement AXStringForRange.
        let rawValue = attribute(element, kAXValueAttribute)
        guard let value = (rawValue as? String) ?? (rawValue as? NSAttributedString)?.string,
              value.utf16.count <= 65_536 else { return nil }
        return substring(value, range: range)
    }

    private static func substring(_ text: String, range: CFRange) -> String? {
        guard let bounds = Range(NSRange(location: range.location, length: range.length), in: text)
        else { return nil }
        return String(text[bounds])
    }
}
