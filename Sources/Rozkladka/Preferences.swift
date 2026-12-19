import Foundation

@MainActor
final class Preferences {
    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    var shortcut: Shortcut {
        get {
            guard let data = defaults.data(forKey: "shortcut"),
                  let shortcut = try? JSONDecoder().decode(Shortcut.self, from: data),
                  shortcut.hasRequiredModifier else { return .standard }
            return shortcut
        }
        set {
            defaults.set(try? JSONEncoder().encode(newValue), forKey: "shortcut")
        }
    }

    var didFinishOnboarding: Bool {
        get { defaults.bool(forKey: "didFinishOnboarding") }
        set { defaults.set(newValue, forKey: "didFinishOnboarding") }
    }

    var switchAfterCorrection: Bool {
        get { defaults.object(forKey: "switchAfterCorrection") as? Bool ?? true }
        set { defaults.set(newValue, forKey: "switchAfterCorrection") }
    }

    var contextLayoutID: String? {
        get { defaults.string(forKey: "contextLayoutID") }
        set { defaults.set(newValue, forKey: "contextLayoutID") }
    }

    var layoutIDs: [String: String] {
        defaults.dictionary(forKey: "preferredLayouts") as? [String: String] ?? [:]
    }

    func setLayout(_ id: String?, for language: String) {
        var ids = layoutIDs
        ids[language] = id
        defaults.set(ids, forKey: "preferredLayouts")
    }
}
