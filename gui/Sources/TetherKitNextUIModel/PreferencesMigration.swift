import Foundation

/// Carries the user's settings over from the preferences domain of an earlier bundle identifier.
///
/// macOS keys preferences by bundle identifier, so without this an update that changes the identifier would look
/// like a new install: no language, layout or network settings.
public enum PreferencesMigration {
    /// Copies every key of `previousDomain` into `currentDomain`, unless the app already has settings of its own
    /// there. Those are newer, and this also makes the copy happen only once. The previous domain is left alone, so
    /// going back to the older version keeps working. Must run before anything reads the preferences.
    @discardableResult
    public static func run(from previousDomain: String, to currentDomain: String,
                           defaults: UserDefaults = .standard) -> Bool {
        let current = defaults.persistentDomain(forName: currentDomain) ?? [:]
        guard previousDomain != currentDomain,
              !InterfaceStylePreference.indicatesExistingInstall(current),
              let previous = defaults.persistentDomain(forName: previousDomain), !previous.isEmpty else { return false }
        defaults.setPersistentDomain(previous.merging(current) { _, existing in existing }, forName: currentDomain)
        return true
    }
}
