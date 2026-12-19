import Foundation
import LayoutCore

struct CheckFailure: Error, CustomStringConvertible {
    let description: String
}

func require(_ condition: Bool, _ message: String) throws {
    guard condition else { throw CheckFailure(description: message) }
}

func checkSystemLayouts() throws {
    let layouts = SystemLayout.available(includeDisabled: true)
    func layout(_ id: String) throws -> KeyboardLayout {
        guard let layout = layouts.first(where: { $0.id == "com.apple.keylayout." + id }) else {
            throw CheckFailure(description: "Missing system layout: \(id)")
        }
        return layout.layout
    }
    let us = try layout("US")
    let ukrainianPC = try layout("Ukrainian-PC")
    let ukrainian = try layout("Ukrainian")
    let french = try layout("French")
    try require(us.convert("GhBdsn 🌍\nsv", to: ukrainianPC) == "ПрИвіт 🌍\nім", "US to Ukrainian – PC")
    try require(ukrainianPC.convert("привіт", to: us) == "ghbdsn", "Ukrainian – PC to US")
    try require(us.convert("ghbdsn", to: ukrainian) == "прівит", "US to standard Ukrainian")
    try require(ukrainian.convert("привіт", to: us) == "ghsdbn", "Standard Ukrainian to US")
    try require(us.convert("qaz", to: french) == "aqw", "US to French AZERTY")
}

func checkAmbiguity() throws {
    let first = KeyboardLayout.Stroke(key: 0, modifiers: 0)
    let second = KeyboardLayout.Stroke(key: 1, modifiers: 0)
    let alternate = KeyboardLayout.Stroke(key: 0, modifiers: 8)
    let ambiguous = KeyboardLayout(output: [first: "a", second: "a"])
    let target = KeyboardLayout(output: [first: "х", second: "ч", alternate: "б"])
    do {
        _ = try ambiguous.convert("a", to: target)
        throw CheckFailure(description: "Conflicting strokes must fail conversion")
    } catch KeyboardLayout.ConversionError.ambiguous("a") {}
    let agreement = KeyboardLayout(output: [first: "х", second: "х"])
    try require(ambiguous.convert("a", to: agreement) == "х", "Equivalent strokes must agree")
    let standard = KeyboardLayout(output: [first: "a", alternate: "a"])
    try require(standard.convert("a", to: target) == "х", "Prefer the standard layer")
    do {
        _ = try standard.convert("a", to: .init(output: [:]))
        throw CheckFailure(description: "Missing target strokes must fail conversion")
    } catch KeyboardLayout.ConversionError.unavailable("a") {}
}

func checkRanges() throws {
    let prefix = "🇺🇦 first\ne\u{301} [hello.!  "
    let range = TextRange.previousToken(in: prefix)
    try require(range == NSRange(location: 14, length: 8), "Find the UTF-16 range and keep punctuation")
    try require(range.map { (prefix as NSString).substring(with: $0) } == "[hello.!", "Extract token")
    try require(TextRange.previousToken(in: "text\n  ") == nil, "Do not cross line boundaries")
    try require(TextRange.previousToken(in: "") == nil, "Handle empty input")
    try require(TextRange.previousToken(in: "partial", truncated: true) == nil, "Reject a cut-off token")
    try require(TextRange.previousToken(in: "partial token", truncated: true)
                == NSRange(location: 8, length: 5), "Accept a complete token in a bounded window")
}

func checkPreferredLayouts() throws {
    struct Layout {
        let id: String
        let language: String?
    }
    let layouts = [Layout(id: "US", language: "en"), Layout(id: "Dvorak", language: "en"),
                   Layout(id: "UA", language: "uk"), Layout(id: "UA-PC", language: "uk"),
                   Layout(id: "Custom", language: nil)]
    func targets(from id: String, preferences: [String: String]) -> [String] {
        PreferredLayouts.targets(layouts, excluding: id, preferences: preferences,
                                 id: \.id, language: \.language).map(\.id)
    }
    try require(targets(from: "US", preferences: ["en": "US", "uk": "UA-PC"]) == ["UA-PC", "Custom"],
                "Keep one preferred target per language and exclude the active layout")
    try require(targets(from: "UA", preferences: ["uk": "UA-PC"]) == ["US", "Dvorak", "UA-PC", "Custom"],
                "Allow switching from another layout in the same language")
    try require(targets(from: "US", preferences: ["uk": "Disabled"]) == ["Dvorak", "UA", "UA-PC", "Custom"],
                "Fall back to enabled layouts when the preference is unavailable")
}

func checkLocalizations() throws {
    let resources = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
        .deletingLastPathComponent().appendingPathComponent("Resources")
    for table in ["Localizable", "ServicesMenu"] {
        func strings(_ language: String) throws -> [String: String] {
            let url = resources.appendingPathComponent("\(language).lproj/\(table).strings")
            let data = try Data(contentsOf: url)
            guard let strings = try PropertyListSerialization.propertyList(from: data, format: nil)
                as? [String: String], !strings.isEmpty else {
                throw CheckFailure(description: "Invalid localization table: \(url.lastPathComponent)")
            }
            return strings
        }
        let english = try strings("en")
        for language in ["uk", "ru"] {
            let translated = try strings(language)
            try require(Set(translated.keys) == Set(english.keys), "Missing keys in \(language) \(table)")
            for (key, value) in english {
                let placeholders = value.components(separatedBy: "%@").count
                try require(translated[key]?.components(separatedBy: "%@").count == placeholders,
                            "Incorrect format placeholders for \(language) \(key)")
            }
        }
    }
}

do {
    try checkSystemLayouts()
    try checkAmbiguity()
    try checkRanges()
    try checkPreferredLayouts()
    try checkLocalizations()
    print("Rozkladka checks passed (system layouts, ambiguity, UTF-16 ranges, preferences, localizations).")
} catch {
    FileHandle.standardError.write(Data("Rozkladka checks failed: \(error)\n".utf8))
    exit(1)
}
