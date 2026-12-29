import Foundation

/// A release version such as `1.3.0` or `1.3.0-beta.6`, ordered as Semantic Versioning does: a version with a
/// suffix comes before the one without it.
public struct ReleaseVersion: Comparable, Sendable {
    private let numbers: [Int]
    private let suffix: [String]

    /// Accepts an optional leading `v`. Nil for anything else that is not digits, dots and a plain suffix.
    public init?(_ text: String) {
        let body = text.hasPrefix("v") ? String(text.dropFirst()) : text
        guard body.range(of: "^[0-9]+(\\.[0-9]+)*(-[0-9A-Za-z]+(\\.[0-9A-Za-z]+)*)?$",
                         options: .regularExpression) != nil else { return nil }
        let parts = body.split(separator: "-", maxSplits: 1)
        var numbers: [Int] = []
        for part in parts[0].split(separator: ".") {
            guard let number = Int(part) else { return nil }
            numbers.append(number)
        }
        while numbers.count > 1, numbers.last == 0 { numbers.removeLast() }  // 1.3 equals 1.3.0
        self.numbers = numbers
        suffix = parts.count > 1 ? parts[1].split(separator: ".").map(String.init) : []
    }

    public var isPrerelease: Bool { !suffix.isEmpty }

    public static func < (lhs: ReleaseVersion, rhs: ReleaseVersion) -> Bool {
        if lhs.numbers != rhs.numbers { return lhs.numbers.lexicographicallyPrecedes(rhs.numbers) }
        guard lhs.isPrerelease, rhs.isPrerelease else { return lhs.isPrerelease && !rhs.isPrerelease }
        for (left, right) in zip(lhs.suffix, rhs.suffix) where left != right {
            switch (Int(left), Int(right)) {
            case let (left?, right?) where left != right: return left < right
            case (_?, nil): return true  // numbers come before words
            case (nil, _?): return false
            default: return left < right
            }
        }
        return lhs.suffix.count < rhs.suffix.count
    }
}

/// Which releases the app offers as updates.
public enum UpdateChannel: String, CaseIterable, Sendable {
    case stable
    /// Test versions as well. A stable version is still offered when it is the newest.
    case development

    public static let storageKey = "updateChannel"

    /// Until the user chooses, a test version follows development and a stable one follows stable. So a tester
    /// who never touched the setting ends on stable once the final version is installed.
    public static func current(stored: String?, runningVersion: String?) -> UpdateChannel {
        if let stored, let chosen = UpdateChannel(rawValue: stored) { return chosen }
        let running = runningVersion.flatMap(ReleaseVersion.init)
        return running?.isPrerelease == true ? .development : .stable
    }

    public func accepts(_ version: ReleaseVersion) -> Bool {
        self == .development || !version.isPrerelease
    }
}

/// Picks a release from GitHub's `/releases` response.
public enum ReleaseSelection {
    /// The update feed that `firmar.yml` attaches to a release.
    public static let feedAsset = "appcast.xml"

    private struct Payload: Decodable {
        struct Asset: Decodable { let name: String }
        let tag_name: String
        let draft: Bool
        let prerelease: Bool
        let assets: [Asset]
    }

    /// The tag of the newest release the channel accepts, by version and not by date. `requiringFeed` leaves out
    /// releases that cannot be installed from inside the app. The tag is always a plain version, safe in a URL.
    public static func newestTag(in data: Data, channel: UpdateChannel, requiringFeed: Bool) throws -> String? {
        try JSONDecoder().decode([Payload].self, from: data)
            .compactMap { release -> (tag: String, version: ReleaseVersion)? in
                guard !release.draft, channel == .development || !release.prerelease,
                      !requiringFeed || release.assets.contains(where: { $0.name == feedAsset }),
                      let version = ReleaseVersion(release.tag_name), channel.accepts(version) else { return nil }
                return (release.tag_name, version)
            }
            .max { $0.version < $1.version }?.tag
    }
}
