import Foundation
import TetherKitNextIPC
import TetherKitNextUIModel

/// Checks GitHub Releases for a newer version in the channel the user follows (stable or development).
///
/// This is the check-only fallback. Release builds update through Sparkle (SoftwareUpdater.swift); builds
/// without a Sparkle public key (local, ad-hoc, CI) use this instead, which only finds the new version and
/// links to its release page. In both cases it feeds the "new version" badge in Settings.
///
/// Privacy: only GitHub's public REST API (the list of releases) is requested, with no local machine information.
/// The automatic check runs at most once a day and fails silently;
/// `defaults write com.issensoftware.tetherkitnext updateCheckDisabled -bool YES` turns it off completely.
enum UpdateChecker {
    struct Release: Equatable, Sendable {
        /// The version number with the v prefix removed, such as "0.2.0".
        let version: String
        /// The release page, guiding the user to the release notes / download.
        let pageURL: URL
    }

    enum Failure: LocalizedError {
        case noReleases
        case badStatus(Int)
        case malformedPayload

        var errorDescription: String? {
            switch self {
            case .noReleases:
                return L(.updateNoReleases)
            case .badStatus(let code):
                return L(.updateHTTPStatus, code)
            case .malformedPayload:
                return L(.updateBadResponse)
            }
        }
    }

    /// The current app's version number, from Info.plist. Releases carry their full version, suffix included
    /// (`1.3.0-beta.6`), in `TetherKitNextReleaseVersion`; other builds have only the numbers from CMakeLists.
    /// The bare executable of `swift run` has no bundle, so it returns nil and development builds do no checking.
    static var currentVersion: String? {
        let info = Bundle.main.infoDictionary
        return info?["TetherKitNextReleaseVersion"] as? String ?? info?["CFBundleShortVersionString"] as? String
    }

    /// The channel in use (Settings › Updates).
    static var channel: UpdateChannel {
        UpdateChannel.current(stored: UserDefaults.standard.string(forKey: UpdateChannel.storageKey),
                              runningVersion: currentVersion)
    }

    /// Whether this is a test version (`1.3.0-beta.6`).
    static var isPrerelease: Bool {
        currentVersion.flatMap(ReleaseVersion.init)?.isPrerelease == true
    }

    /// Gets the newest release of the channel in use. `requiringFeed`: only releases the app can install itself.
    static func fetchLatestRelease(requiringFeed: Bool = false) async throws -> Release {
        var request = URLRequest(url: endpoint)
        request.timeoutInterval = 10
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")

        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse else { throw Failure.malformedPayload }
        guard http.statusCode != 404 else { throw Failure.noReleases }
        guard http.statusCode == 200 else { throw Failure.badStatus(http.statusCode) }

        guard let tag = try ReleaseSelection.newestTag(in: data, channel: channel, requiringFeed: requiringFeed)
        else { throw Failure.noReleases }
        // Built here and not read from the response: it is opened with NSWorkspace, and the tag is a plain version.
        guard let pageURL = projectURL?.appendingPathComponent("releases/tag/\(tag)")
        else { throw Failure.malformedPayload }
        return Release(version: normalize(tag), pageURL: pageURL)
    }

    /// The Sparkle feed attached to a release.
    static func feedURL(of release: Release) -> URL? {
        projectURL?.appendingPathComponent("releases/download/v\(release.version)/\(ReleaseSelection.feedAsset)")
    }

    /// Whether candidate is newer than current. False when either cannot be parsed: no hint is better than one
    /// for a malformed tag.
    static func isNewer(_ candidate: String, than current: String) -> Bool {
        guard let candidate = ReleaseVersion(candidate), let current = ReleaseVersion(current) else { return false }
        return candidate > current
    }

    // MARK: - Implementation

    /// `owner/repo` whose GitHub releases carry the DMGs. Read from the `TetherKitNextUpdateRepository` Info.plist
    /// key so a fork publishes to (and checks) its own releases without code changes.
    static var repository: String {
        let configured = Bundle.main.object(forInfoDictionaryKey: "TetherKitNextUpdateRepository")
            as? String
        let value = configured?.trimmingCharacters(in: .whitespaces) ?? ""
        // Only accept a plain "owner/repo"; anything else falls back.
        let valid = value.range(of: "^[A-Za-z0-9-]+/[A-Za-z0-9._-]+$",
                                options: .regularExpression) != nil
        return valid ? value : "Issen-Software-Group/TetherKitNext"
    }

    static var projectURL: URL? { URL(string: "https://github.com/\(repository)") }

    private static var endpoint: URL {
        URL(string: "https://api.github.com/repos/\(repository)/releases?per_page=100")!
    }

    /// Strips the common v prefix of a tag.
    private static func normalize(_ tag: String) -> String {
        var tag = tag
        if tag.hasPrefix("v") { tag.removeFirst() }
        return tag
    }
}
