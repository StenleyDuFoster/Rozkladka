import Carbon
import Foundation

public struct KeyboardLayout: Sendable {
    public struct Stroke: Hashable, Sendable {
        public let key: UInt16
        public let modifiers: UInt32

        public init(key: UInt16, modifiers: UInt32) {
            self.key = key
            self.modifiers = modifiers
        }
    }

    private let output: [Stroke: Character]
    private let strokes: [Character: [Stroke]]

    public init(output: [Stroke: Character]) {
        self.output = output
        self.strokes = Dictionary(grouping: output, by: \.value)
            .mapValues { $0.map(\.key) }
    }

    public enum ConversionError: Error, Equatable {
        case ambiguous(Character)
        case unavailable(Character)
    }

    public func convert(_ text: String, to target: KeyboardLayout) throws -> String {
        var result = ""
        result.reserveCapacity(text.utf8.count)
        for character in text {
            guard !character.isWhitespace, let candidates = strokes[character] else {
                result.append(character)
                continue
            }
            // Prefer plain and shifted keys over alternate Option-layer aliases.
            guard let lowestCost = candidates.map(Self.cost).min() else {
                result.append(character)
                continue
            }
            let destinations = Set(candidates.filter { Self.cost($0) == lowestCost }.map {
                target.output[$0]
            })
            guard destinations.count == 1 else { throw ConversionError.ambiguous(character) }
            guard let replacement = destinations.first ?? nil else {
                throw ConversionError.unavailable(character)
            }
            result.append(replacement)
        }
        return result
    }

    package func character(for stroke: Stroke) -> Character? {
        output[stroke]
    }

    private static func cost(_ stroke: Stroke) -> Int {
        stroke.modifiers & UInt32(optionKey >> 8) == 0 ? 0 : 1
    }
}

public struct SystemLayout {
    public let id: String
    public let name: String
    public let language: String?
    public let layout: KeyboardLayout
    private let source: TISInputSource

    public static func current() -> Self? {
        guard let source = TISCopyCurrentKeyboardInputSource()?.takeRetainedValue() else {
            return nil
        }
        return Self(source)
    }

    public static func enabled() -> [Self] {
        available(includeDisabled: false)
    }

    package static func installedLayout(id: String) -> KeyboardLayout? {
        let filter = [kTISPropertyInputSourceID as String: id]
        guard let list = TISCreateInputSourceList(filter as CFDictionary, true)?.takeRetainedValue(),
              let first = (list as NSArray).firstObject else { return nil }
        return Self(first as! TISInputSource)?.layout
    }

    package static func available(includeDisabled: Bool) -> [Self] {
        guard let list = TISCreateInputSourceList(nil, includeDisabled)?.takeRetainedValue() else {
            return []
        }
        return (list as NSArray).compactMap { item in
            let source = item as! TISInputSource // TIS returns an array of TISInputSource references.
            guard includeDisabled
                    || property(source, kTISPropertyInputSourceIsSelectCapable, as: CFBoolean.self)
                        .map(CFBooleanGetValue) == true else { return nil }
            return Self(source)
        }.sorted { ($0.name, $0.id) < ($1.name, $1.id) }
    }

    public func select() -> OSStatus {
        TISSelectInputSource(source)
    }

    private init?(_ source: TISInputSource) {
        guard let type = Self.property(source, kTISPropertyInputSourceType, as: CFString.self),
              CFEqual(type, kTISTypeKeyboardLayout),
              let id = Self.property(source, kTISPropertyInputSourceID, as: CFString.self),
              let data = Self.property(source, kTISPropertyUnicodeKeyLayoutData, as: CFData.self),
              let bytes = CFDataGetBytePtr(data) else { return nil }
        self.id = id as String
        self.name = Self.property(source, kTISPropertyLocalizedName, as: CFString.self)
            .map { $0 as String } ?? self.id
        let tag = Self.property(source, kTISPropertyInputSourceLanguages, as: CFArray.self)
            .flatMap { ($0 as NSArray).firstObject as? String }
        self.language = tag.flatMap { Locale(identifier: $0).language.languageCode?.identifier }
        self.source = source

        let keyboard = UnsafeRawPointer(bytes).assumingMemoryBound(to: UCKeyboardLayout.self)
        let keyboardType = UInt32(LMGetKbdType())
        let layers = [0, shiftKey, optionKey, shiftKey | optionKey].map { UInt32($0 >> 8) }
        var output: [KeyboardLayout.Stroke: Character] = [:]
        var buffer = [UniChar](repeating: 0, count: 255)
        for modifiers in layers {
            for key in UInt16(0)..<128 {
                var state: UInt32 = 0
                var length = 0
                let status = UCKeyTranslate(
                    keyboard, key, UInt16(kUCKeyActionDown), modifiers, keyboardType,
                    0, &state, buffer.count, &length, &buffer
                )
                guard status == noErr, state == 0, length > 0 else { continue }
                let text = String(decoding: buffer.prefix(length), as: UTF16.self)
                guard text.count == 1, let character = text.first,
                      !character.unicodeScalars.contains(where: CharacterSet.controlCharacters.contains)
                else { continue }
                output[.init(key: key, modifiers: modifiers)] = character
            }
        }
        guard !output.isEmpty else { return nil }
        self.layout = KeyboardLayout(output: output)
    }

    private static func property<T: AnyObject>(
        _ source: TISInputSource, _ key: CFString, as type: T.Type
    ) -> T? {
        guard let pointer = TISGetInputSourceProperty(source, key) else { return nil }
        return Unmanaged<T>.fromOpaque(pointer).takeUnretainedValue()
    }
}
