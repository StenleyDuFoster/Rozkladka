import AppKit
import ApplicationServices
import Carbon

@MainActor
struct FocusedText {
    enum Failure: LocalizedError {
        case permission, unsupported, noText, selectionChanged, replacement, clipboard, unconfirmed, modifiersHeld

        var errorDescription: String? {
            switch self {
            case .permission: tr("error.permission")
            case .unsupported: tr("error.unsupported")
            case .noText: tr("error.noText")
            case .selectionChanged: tr("error.selectionChanged")
            case .replacement: tr("error.replacement")
            case .clipboard: tr("error.clipboard")
            case .unconfirmed: tr("error.unconfirmed")
            case .modifiersHeld: tr("error.modifiersHeld")
            }
        }
    }

    private let element: AXUIElement
    private let pid: pid_t
    private let originalSelection: CFRange
    private let range: CFRange
    let text: String

    static func capture() async throws -> Self {
        guard AXIsProcessTrusted() else { throw Failure.permission }
        guard let pid = NSWorkspace.shared.frontmostApplication?.processIdentifier else {
            throw Failure.unsupported
        }
        let (element, selection) = try await editableSelection(for: pid)

        guard !hasMultipleSelections(element) else { throw Failure.unsupported }

        if selection.length > 0 {
            guard let text = selectionText(of: element, range: selection)
            else { throw Failure.unsupported }
            return Self(element: element, pid: pid, originalSelection: selection,
                        range: selection, text: text)
        }

        guard let text = wholeText(of: element) else { throw Failure.unsupported }
        guard !text.isEmpty else { throw Failure.noText }
        let length = text.utf16.count
        guard selection.location <= length else { throw Failure.unsupported }
        return Self(element: element, pid: pid, originalSelection: selection,
                    range: CFRange(location: 0, length: length), text: text)
    }

    func replace(with replacement: String) async throws {
        guard selectionIsUnchanged() else { throw Failure.selectionChanged }
        let wasUnselected = originalSelection.length == 0
        do {
            if wasUnselected {
                guard Self.wholeText(of: element) == text else { throw Failure.selectionChanged }
                try await selectWholeField()
            }
            guard hasSelection(range, text: text) else { throw Failure.selectionChanged }

            // Codex exposes the selection through Accessibility. Use the editor's
            // normal paste command to update the web composer and its undo history.
            if !isCodex, Self.settable(element, kAXSelectedTextAttribute) {
                let status = AXUIElementSetAttributeValue(element, kAXSelectedTextAttribute as CFString,
                                                          replacement as CFString)
                if status == .success {
                    if wasUnselected, isStillFocused() {
                        _ = Self.select(CFRange(location: replacement.utf16.count, length: 0), in: element)
                    }
                    return
                }
                guard status == .attributeUnsupported || status == .notImplemented
                else { throw Failure.replacement }
            }

            guard supportsKeyEventReplacement else { throw Failure.unsupported }
            let insertedRange = CFRange(location: range.location, length: replacement.utf16.count)
            try await EditorPaste.paste(replacement, to: pid,
                                       selectionIsCurrent: { hasSelection(range, text: text) },
                                       didReplace: {
                isStillFocused() && Self.string(in: insertedRange, of: element) == replacement
                    && !hasSelection(range, text: text)
            })
        } catch {
            if wasUnselected, hasSelection(range, text: text) {
                _ = Self.select(originalSelection, in: element)
            }
            throw error
        }
    }

    private func selectWholeField() async throws {
        if Self.settable(element, kAXSelectedTextRangeAttribute),
           Self.select(range, in: element), try await waitForSelection(range, text: text) {
            return
        }
        guard supportsKeyEventReplacement else { throw Failure.unsupported }
        try await EditorPaste.waitForModifierRelease(while: selectionIsUnchanged)
        guard selectionIsUnchanged(), Self.wholeText(of: element) == text,
              EditorPaste.sendCommand(kVK_ANSI_A, to: pid),
              try await waitForSelection(range, text: text) else { throw Failure.replacement }
    }

    private var isCodex: Bool {
        NSRunningApplication(processIdentifier: pid)?.bundleIdentifier == "com.openai.codex"
    }

    private var supportsKeyEventReplacement: Bool {
        !IsSecureEventInputEnabled() && (isCodex || Self.settable(element, kAXValueAttribute))
    }

    private func selectionIsUnchanged() -> Bool {
        isStillFocused() && !Self.hasMultipleSelections(element)
            && Self.sameRange(Self.selectedRange(of: element), originalSelection)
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
        guard let text = string(in: range, of: element), text.utf16.count == range.length
        else { return nil }
        return text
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

    private static func wholeText(of element: AXUIElement) -> String? {
        if let count = attribute(element, kAXNumberOfCharactersAttribute) as? Int, count > 0 {
            return string(in: CFRange(location: 0, length: count), of: element)
        }
        return textValue(of: element)
    }

    private static func textValue(of element: AXUIElement) -> String? {
        let value = attribute(element, kAXValueAttribute)
        return (value as? String) ?? (value as? NSAttributedString)?.string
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
        guard let value = textValue(of: element) else { return nil }
        return substring(value, range: range)
    }

    private static func substring(_ text: String, range: CFRange) -> String? {
        guard let bounds = Range(NSRange(location: range.location, length: range.length), in: text)
        else { return nil }
        return String(text[bounds])
    }
}
