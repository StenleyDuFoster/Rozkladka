import AppKit
import Carbon
import LayoutCore

struct Shortcut: Codable, Equatable {
    let key: UInt32
    let modifiers: UInt32

    static let standard = Shortcut(key: UInt32(kVK_ANSI_R), modifiers: UInt32(controlKey | cmdKey))

    // Use a stable reference layout even when it is disabled in System Settings.
    private static let reference = SystemLayout.installedLayout(id: "com.apple.keylayout.ABC")
        ?? SystemLayout.installedLayout(id: "com.apple.keylayout.US")

    private static let specialKeys: [UInt32: String] = [
        UInt32(kVK_Return): "↩", UInt32(kVK_Tab): "⇥", UInt32(kVK_Space): "␣",
        UInt32(kVK_Delete): "⌫", UInt32(kVK_ANSI_KeypadEnter): "⌤",
        UInt32(kVK_Home): "↖", UInt32(kVK_PageUp): "⇞", UInt32(kVK_ForwardDelete): "⌦",
        UInt32(kVK_End): "↘", UInt32(kVK_PageDown): "⇟", UInt32(kVK_LeftArrow): "←",
        UInt32(kVK_RightArrow): "→", UInt32(kVK_DownArrow): "↓", UInt32(kVK_UpArrow): "↑"
    ]
    private static let functionKeys = [
        kVK_F1, kVK_F2, kVK_F3, kVK_F4, kVK_F5, kVK_F6, kVK_F7, kVK_F8, kVK_F9, kVK_F10,
        kVK_F11, kVK_F12, kVK_F13, kVK_F14, kVK_F15, kVK_F16, kVK_F17, kVK_F18, kVK_F19, kVK_F20
    ].map { UInt32($0) }

    var label: String {
        let symbols = [(controlKey, "⌃"), (optionKey, "⌥"), (shiftKey, "⇧"), (cmdKey, "⌘")]
        return symbols.compactMap { modifiers & UInt32($0.0) != 0 ? $0.1 : nil }.joined() + keyLabel
    }

    private var keyLabel: String {
        if let special = Self.specialKeys[key] { return special }
        if let function = Self.functionKeys.firstIndex(of: key) { return "F\(function + 1)" }
        if let code = UInt16(exactly: key),
           let character = Self.reference?.character(for: .init(key: code, modifiers: 0)) {
            return String(character).uppercased()
        }
        return tr("shortcut.keyCode", Int(key))
    }

    var hasRequiredModifier: Bool { modifiers & UInt32(cmdKey | controlKey) != 0 }

    @MainActor
    static func recorded(from event: NSEvent) -> Self? {
        let modifiers = [(NSEvent.ModifierFlags.control, controlKey), (.option, optionKey),
                         (.shift, shiftKey), (.command, cmdKey)]
            .reduce(UInt32(0)) { event.modifierFlags.contains($1.0) ? $0 | UInt32($1.1) : $0 }
        let shortcut = Self(key: UInt32(event.keyCode), modifiers: modifiers)
        return shortcut.hasRequiredModifier ? shortcut : nil
    }

}

@MainActor
final class GlobalHotKey {
    private nonisolated static let signature: OSType = 0x525A4B44 // RZKD

    private var handler: EventHandlerRef?
    private var hotKey: EventHotKeyRef?
    private var activeID: UInt32 = 0
    private var registeredShortcut: Shortcut?

    func register(_ shortcut: Shortcut) -> OSStatus {
        if let current = registeredShortcut, current.key == shortcut.key,
           current.modifiers == shortcut.modifiers { return noErr }
        let eventTarget = GetApplicationEventTarget()
        if handler == nil {
            var type = EventTypeSpec(eventClass: OSType(kEventClassKeyboard),
                                     eventKind: UInt32(kEventHotKeyPressed))
            let status = InstallEventHandler(eventTarget, hotKeyPressed, 1, &type, nil, &handler)
            guard status == noErr else { return status }
        }

        // Exclusive registration reports occupied shortcuts. A shared registration
        // can succeed even when another app prevents this app from receiving events.
        // Register first so a conflict leaves the previous binding active.
        let id = activeID == 1 ? UInt32(2) : UInt32(1)
        var newHotKey: EventHotKeyRef?
        let status = RegisterEventHotKey(shortcut.key, shortcut.modifiers,
                                         EventHotKeyID(signature: Self.signature, id: id),
                                         eventTarget, OptionBits(kEventHotKeyExclusive), &newHotKey)
        guard status == noErr else { return status }
        if let hotKey { UnregisterEventHotKey(hotKey) }
        hotKey = newHotKey
        activeID = id
        registeredShortcut = shortcut
        return noErr
    }

    func handle(id: UInt32) async {
        guard id == activeID else { return }
        await AppDelegate.current?.fixText()
    }

    func unregister() {
        if let hotKey { UnregisterEventHotKey(hotKey) }
        if let handler { RemoveEventHandler(handler) }
        hotKey = nil
        handler = nil
        activeID = 0
        registeredShortcut = nil
    }

    fileprivate nonisolated static func matches(_ id: EventHotKeyID) -> Bool {
        id.signature == signature
    }
}

private func hotKeyPressed(
    _: EventHandlerCallRef?, _ event: EventRef?, _: UnsafeMutableRawPointer?
) -> OSStatus {
    guard let event else { return OSStatus(eventNotHandledErr) }
    var id = EventHotKeyID()
    let status = GetEventParameter(event, EventParamName(kEventParamDirectObject),
                                   EventParamType(typeEventHotKeyID), nil,
                                   MemoryLayout<EventHotKeyID>.size, nil, &id)
    guard status == noErr, GlobalHotKey.matches(id) else { return OSStatus(eventNotHandledErr) }
    let hotKeyID = id.id
    Task { @MainActor in await AppDelegate.current?.hotKey.handle(id: hotKeyID) }
    return noErr
}
