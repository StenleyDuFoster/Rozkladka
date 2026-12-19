import AppKit
import Carbon

struct Shortcut: Codable, Equatable {
    let key: UInt32
    let modifiers: UInt32
    let keyLabel: String

    static let standard = Shortcut(key: UInt32(kVK_ANSI_R), modifiers: UInt32(controlKey | cmdKey),
                                   keyLabel: "R")

    var label: String {
        let symbols = [(controlKey, "⌃"), (optionKey, "⌥"), (shiftKey, "⇧"), (cmdKey, "⌘")]
        return symbols.compactMap { modifiers & UInt32($0.0) != 0 ? $0.1 : nil }.joined() + keyLabel
    }

    var hasRequiredModifier: Bool { modifiers & UInt32(cmdKey | controlKey) != 0 }

    @MainActor
    static func recorded(from event: NSEvent) -> Self? {
        let modifiers = [(NSEvent.ModifierFlags.control, controlKey), (.option, optionKey),
                         (.shift, shiftKey), (.command, cmdKey)]
            .reduce(UInt32(0)) { event.modifierFlags.contains($1.0) ? $0 | UInt32($1.1) : $0 }
        let specialKeys: [UInt16: String] = [
            36: "↩", 48: "⇥", 49: "␣", 51: "⌫", 76: "⌤", 115: "↖", 116: "⇞",
            117: "⌦", 119: "↘", 121: "⇟", 123: "←", 124: "→", 125: "↓", 126: "↑"
        ]
        let functions: [UInt16] = [122, 120, 99, 118, 96, 97, 98, 100, 101, 109, 103, 111]
        let label = specialKeys[event.keyCode]
            ?? functions.firstIndex(of: event.keyCode).map { "F\($0 + 1)" }
            ?? event.charactersIgnoringModifiers?.uppercased()
        guard let label, !label.isEmpty,
              !label.unicodeScalars.contains(where: CharacterSet.controlCharacters.contains) else {
            return nil
        }
        let shortcut = Self(key: UInt32(event.keyCode), modifiers: modifiers, keyLabel: label)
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

        // Register the new binding first so a conflict leaves the previous binding active.
        let id = activeID == 1 ? UInt32(2) : UInt32(1)
        var newHotKey: EventHotKeyRef?
        let status = RegisterEventHotKey(shortcut.key, shortcut.modifiers,
                                         EventHotKeyID(signature: Self.signature, id: id),
                                         eventTarget, 0, &newHotKey)
        guard status == noErr else { return status }
        if let hotKey { UnregisterEventHotKey(hotKey) }
        hotKey = newHotKey
        activeID = id
        registeredShortcut = shortcut
        return noErr
    }

    func handle(id: UInt32) {
        guard id == activeID else { return }
        AppDelegate.current?.fixText()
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
    Task { @MainActor in AppDelegate.current?.hotKey.handle(id: hotKeyID) }
    return noErr
}
