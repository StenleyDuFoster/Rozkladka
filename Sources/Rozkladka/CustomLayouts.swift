import Carbon
import Foundation
import LayoutCore

struct CustomLayout: Codable {
    static let layers = [0, shiftKey, optionKey, shiftKey | optionKey].map { UInt32($0 >> 8) }
    static let keys: [UInt16] = [
        50, 18, 19, 20, 21, 23, 22, 26, 28, 25, 29, 27, 24,
        12, 13, 14, 15, 17, 16, 32, 34, 31, 35, 33, 30, 42,
        0, 1, 2, 3, 5, 4, 38, 40, 37, 41, 39,
        10, 6, 7, 8, 9, 11, 45, 46, 43, 47, 44, 49, 93, 94
    ]

    var id = UUID()
    var name: String
    var language: String?
    var outputs: [[UInt16: String]]

    init(base: SystemLayout) {
        name = tr("custom.copyName", base.name)
        language = base.language
        outputs = Self.layers.map { modifiers in
            Dictionary(uniqueKeysWithValues: (UInt16(0)..<128).compactMap { key in
                base.layout.character(for: .init(key: key, modifiers: modifiers))
                    .map { (key, String($0)) }
            })
        }
    }

    var sourceID: String { "org.rozkladka.keylayout.\(id.uuidString.lowercased())" }

    func xml() throws -> Data {
        guard outputs.count == Self.layers.count,
              outputs.joined().allSatisfy({ key, value in
                  key < 128 && (value.isEmpty || value.count == 1) && value.utf16.count <= 64
                      && !value.unicodeScalars.contains(where: {
                          CharacterSet.controlCharacters.contains($0) || $0.value == 0xFFFE || $0.value == 0xFFFF
                      })
              }) else { throw CustomLayoutError.invalidCharacter }
        let modifiers = [
            "", "anyShift", "anyOption", "anyShift anyOption",
            "caps", "caps anyShift", "caps anyOption", "caps anyShift anyOption"
        ]
        let selections = modifiers.enumerated().map { index, keys in
            "<keyMapSelect mapIndex=\"\(index)\"><modifier keys=\"\(keys)\"/></keyMapSelect>"
        }.joined(separator: "\n")
        let controls: [UInt16: String] = [36: "&#13;", 48: "&#9;", 51: "&#127;", 76: "&#13;"]
        let withCaps = outputs.enumerated().map { index, layer in
            var adjusted = layer
            for (key, character) in layer {
                if let paired = outputs[index ^ 1][key],
                   character.lowercased() == paired.lowercased(), character != paired {
                    adjusted[key] = paired
                }
            }
            return adjusted
        }
        let maps = (outputs + withCaps).enumerated().map { index, layer in
            let keys = layer.mapValues(Self.escaped).merging(controls) { _, control in control }
            let entries = keys.sorted { $0.key < $1.key }.map { key, output in
                "<key code=\"\(key)\" output=\"\(output)\"/>"
            }.joined(separator: "\n")
            return "<keyMap index=\"\(index)\">\n\(entries)\n</keyMap>"
        }.joined(separator: "\n")
        let keyboardID = -10_000 - (Int(id.uuid.0) * 256 + Int(id.uuid.1)) % 20_000
        let longest = outputs.joined().map { $0.value.utf16.count }.max() ?? 1
        let xml = """
        <?xml version="1.0" encoding="UTF-8"?>
        <!DOCTYPE keyboard SYSTEM "file://localhost/System/Library/DTDs/KeyboardLayout.dtd">
        <keyboard group="126" id="\(keyboardID)" name="\(Self.escaped(name))" maxout="\(max(1, longest))">
        <layouts><layout first="0" last="255" modifiers="modifiers" mapSet="keys"/></layouts>
        <modifierMap id="modifiers" defaultIndex="0">
        \(selections)
        </modifierMap>
        <keyMapSet id="keys">
        \(maps)
        </keyMapSet>
        </keyboard>
        """
        return Data(xml.utf8)
    }

    private static func escaped(_ text: String) -> String {
        text.replacingOccurrences(of: "&", with: "&amp;")
            .replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;")
            .replacingOccurrences(of: "\"", with: "&quot;")
    }
}

enum CustomLayoutError: LocalizedError {
    case name, invalidCharacter, collision

    var errorDescription: String? {
        switch self {
        case .name: tr("custom.errorName")
        case .invalidCharacter: tr("custom.errorCharacter")
        case .collision: tr("custom.errorCollision")
        }
    }
}

@MainActor
enum CustomLayoutStore {
    private static let root = URL.libraryDirectory.appendingPathComponent("Keyboard Layouts", isDirectory: true)
    private static let manager = FileManager.default

    static func installed() -> [CustomLayout] {
        let files = (try? manager.contentsOfDirectory(at: root, includingPropertiesForKeys: nil)) ?? []
        return files.compactMap(read).sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    static func save(_ layout: CustomLayout) throws -> Bool {
        guard !layout.name.isEmpty, layout.name.utf8.count <= 64,
              !layout.name.unicodeScalars.contains(where: {
                  CharacterSet.controlCharacters.contains($0) || "/:".unicodeScalars.contains($0)
                      || $0.value == 0xFFFE || $0.value == 0xFFFF
              }) else { throw CustomLayoutError.name }
        guard !installed().contains(where: {
            $0.id != layout.id && $0.name.caseInsensitiveCompare(layout.name) == .orderedSame
        }) else { throw CustomLayoutError.collision }

        let xml = try layout.xml()
        try manager.createDirectory(at: root, withIntermediateDirectories: true)
        let destination = bundleURL(for: layout.id)
        let exists = manager.fileExists(atPath: destination.path)
        if exists, read(destination)?.id != layout.id { throw CustomLayoutError.collision }
        let staged = root.appendingPathComponent(".rozkladka-\(UUID().uuidString)", isDirectory: true)
        defer { try? manager.removeItem(at: staged) }
        let contents = staged.appendingPathComponent("Contents", isDirectory: true)
        let resources = contents.appendingPathComponent("Resources", isDirectory: true)
        try manager.createDirectory(at: resources, withIntermediateDirectories: true)
        var inputSource = ["TISInputSourceID": layout.sourceID]
        inputSource["TISIntendedLanguage"] = layout.language
        let plist: [String: Any] = [
            "CFBundleIdentifier": "org.rozkladka.keyboardlayout.\(layout.id.uuidString.lowercased())",
            "CFBundleName": layout.name, "CFBundlePackageType": "BNDL", "CFBundleVersion": "1",
            "KLInfo_\(layout.name)": inputSource
        ]
        let info = try PropertyListSerialization.data(fromPropertyList: plist, format: .xml, options: 0)
        try info.write(to: contents.appendingPathComponent("Info.plist"))
        try xml.write(to: resources.appendingPathComponent(layout.name).appendingPathExtension("keylayout"))
        try JSONEncoder().encode(layout).write(to: profileURL(in: staged))
        if exists {
            _ = try manager.replaceItemAt(destination, withItemAt: staged)
        } else {
            try manager.moveItem(at: staged, to: destination)
        }
        return TISRegisterInputSource(destination as CFURL) == noErr
    }

    private static func bundleURL(for id: UUID) -> URL {
        root.appendingPathComponent("Rozkladka-\(id.uuidString).bundle", isDirectory: true)
    }

    private static func profileURL(in bundle: URL) -> URL {
        bundle.appendingPathComponent("Contents/Resources/Rozkladka.json")
    }

    private static func read(_ bundle: URL) -> CustomLayout? {
        guard bundle.lastPathComponent.hasPrefix("Rozkladka-"), bundle.pathExtension == "bundle",
              (try? bundle.resourceValues(forKeys: [.isSymbolicLinkKey]).isSymbolicLink) == false,
              let data = try? Data(contentsOf: profileURL(in: bundle)),
              let layout = try? JSONDecoder().decode(CustomLayout.self, from: data),
              layout.outputs.count == CustomLayout.layers.count,
              bundle.lastPathComponent == bundleURL(for: layout.id).lastPathComponent else { return nil }
        return layout
    }
}
