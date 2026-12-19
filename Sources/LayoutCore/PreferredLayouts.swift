public enum PreferredLayouts {
    /// Disabled preferences are ignored. Layouts without a language remain independent.
    public static func targets<T>(
        _ layouts: [T], excluding sourceID: String, preferences: [String: String],
        id: (T) -> String, language: (T) -> String?
    ) -> [T] {
        let enabledIDs = Set(layouts.map(id))
        return layouts.filter { layout in
            let layoutID = id(layout)
            guard layoutID != sourceID else { return false }
            guard let language = language(layout), let preferred = preferences[language],
                  enabledIDs.contains(preferred) else { return true }
            return layoutID == preferred
        }
    }
}
