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
              !indicatesExistingInstall(current),
              let previous = defaults.persistentDomain(forName: previousDomain), !previous.isEmpty else { return false }
        defaults.setPersistentDomain(previous.merging(current) { _, existing in existing }, forName: currentDomain)
        return true
    }

    /// Whether a preferences domain shows that the app was used before. Only the app's own keys count: AppKit and
    /// frameworks write theirs (status item position, window frames, Sparkle's `SU…` state) during the very first
    /// launch, before this is measured.
    public static func indicatesExistingInstall(_ domain: [String: Any]?) -> Bool {
        guard let domain else { return false }
        let systemPrefixes = ["NS", "Apple", "com.apple.", "SU", "WebKit"]
        return domain.keys.contains { key in !systemPrefixes.contains(where: key.hasPrefix) }
    }
}
