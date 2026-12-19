import AppKit
import ApplicationServices
import LayoutCore

@MainActor
struct FocusedText {
    enum Failure: LocalizedError {
        case permission, unsupported, noText, selectionChanged, replacement

        var errorDescription: String? {
            switch self {
            case .permission: tr("error.permission")
            case .unsupported: tr("error.unsupported")
            case .noText: tr("error.noText")
            case .selectionChanged: tr("error.selectionChanged")
            case .replacement: tr("error.replacement")
            }
        }
    }

    private let element: AXUIElement
    private let pid: pid_t
    private let originalSelection: CFRange
    private let range: CFRange
    let text: String

    static func capture() throws -> Self {
        guard AXIsProcessTrusted() else { throw Failure.permission }
        guard let app = NSWorkspace.shared.frontmostApplication,
              let element = focusedElement(for: app.processIdentifier) else {
            throw Failure.unsupported
        }
        let role = attribute(element, kAXRoleAttribute) as? String
        let subrole = attribute(element, kAXSubroleAttribute) as? String
        guard role == kAXTextFieldRole || role == kAXTextAreaRole,
              subrole != kAXSecureTextFieldSubrole,
              settable(element, kAXSelectedTextAttribute),
              let selection = selectedRange(of: element) else { throw Failure.unsupported }
        let pid = app.processIdentifier

        if selection.length > 0 {
            guard !hasMultipleSelections(element) else { throw Failure.unsupported }
            guard let text = attribute(element, kAXSelectedTextAttribute) as? String,
                  text.utf16.count == selection.length else { throw Failure.unsupported }
            return Self(element: element, pid: pid, originalSelection: selection,
                        range: selection, text: text)
        }

        guard settable(element, kAXSelectedTextRangeAttribute) else { throw Failure.unsupported }
        let start = max(0, selection.location - 2048)
        let prefixRange = CFRange(location: start, length: selection.location - start)
        guard let prefix = string(in: prefixRange, of: element) else { throw Failure.unsupported }
        guard let word = TextRange.previousToken(in: prefix, truncated: start > 0),
              let text = substring(prefix, range: CFRange(location: word.location, length: word.length))
        else { throw Failure.noText }

        return Self(element: element, pid: pid, originalSelection: selection,
                    range: CFRange(location: start + word.location, length: word.length), text: text)
    }

    func replace(with replacement: String) throws {
        guard isStillFocused(), !Self.hasMultipleSelections(element),
              Self.sameRange(Self.selectedRange(of: element), originalSelection)
        else { throw Failure.selectionChanged }
        let needsSelection = originalSelection.length == 0
        if needsSelection {
            guard Self.string(in: range, of: element) == text else { throw Failure.selectionChanged }
            guard Self.select(range, in: element) else { throw Failure.replacement }
        }
        guard isStillFocused(),
              Self.sameRange(Self.selectedRange(of: element), range),
              (Self.attribute(element, kAXSelectedTextAttribute) as? String) == text else {
            restoreSelection(afterSelecting: needsSelection)
            throw Failure.selectionChanged
        }

        let status = AXUIElementSetAttributeValue(element, kAXSelectedTextAttribute as CFString,
                                                  replacement as CFString)
        guard status == .success else {
            restoreSelection(afterSelecting: needsSelection)
            throw Failure.replacement
        }
        if needsSelection, isStillFocused() {
            let caret = originalSelection.location - range.length + replacement.utf16.count
            _ = Self.select(CFRange(location: caret, length: 0), in: element)
        }
    }

    private func restoreSelection(afterSelecting: Bool) {
        if afterSelecting, isStillFocused(), Self.sameRange(Self.selectedRange(of: element), range),
           (Self.attribute(element, kAXSelectedTextAttribute) as? String) == text {
            _ = Self.select(originalSelection, in: element)
        }
    }

    private func isStillFocused() -> Bool {
        guard NSWorkspace.shared.frontmostApplication?.processIdentifier == pid,
              let focused = Self.focusedElement(for: pid) else { return false }
        return CFEqual(focused, element)
    }

    private static func focusedElement(for pid: pid_t) -> AXUIElement? {
        let app = AXUIElementCreateApplication(pid)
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
        }
        // Some standard fields expose their value but do not implement AXStringForRange.
        guard let size = attribute(element, kAXNumberOfCharactersAttribute) as? Int, size <= 65_536,
              let value = attribute(element, kAXValueAttribute) as? String,
              value.utf16.count == size else { return nil }
        return substring(value, range: range)
    }

    private static func substring(_ text: String, range: CFRange) -> String? {
        guard let bounds = Range(NSRange(location: range.location, length: range.length), in: text)
        else { return nil }
        return String(text[bounds])
    }
}
