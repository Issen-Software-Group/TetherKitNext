import XCTest

@testable import TetherKitNextUIModel

final class ReleaseSelectionTests: XCTestCase {
    private func version(_ text: String) throws -> ReleaseVersion {
        try XCTUnwrap(ReleaseVersion(text), text)
    }

    func testOrdering() throws {
        let ordered = ["1.2.0", "1.3.0-alpha", "1.3.0-beta", "1.3.0-beta.2", "1.3.0-beta.10", "1.3.0-rc.1", "1.3.0",
                       "1.3.1-beta.1", "1.10.0"]
        for (lower, higher) in zip(ordered, ordered.dropFirst()) {
            XCTAssertLessThan(try version(lower), try version(higher), "\(lower) < \(higher)")
            XCTAssertFalse(try version(higher) < version(lower))
        }
        XCTAssertEqual(try version("v1.3.0"), try version("1.3"))
    }

    func testRejectsAnythingThatIsNotAVersion() {
        for text in ["", "v", "latest", "1.3.0/../x", "1.3.0-", "1..3", "1.3.0-beta 1", "99999999999999999999"] {
            XCTAssertNil(ReleaseVersion(text), text)
        }
    }

    func testChannelDefaultsToTheRunningVersionUntilChosen() {
        XCTAssertEqual(UpdateChannel.current(stored: nil, runningVersion: "1.3.0-beta.6"), .development)
        XCTAssertEqual(UpdateChannel.current(stored: nil, runningVersion: "1.3.0"), .stable)
        XCTAssertEqual(UpdateChannel.current(stored: nil, runningVersion: nil), .stable)
        XCTAssertEqual(UpdateChannel.current(stored: "stable", runningVersion: "1.3.0-beta.6"), .stable)
        XCTAssertEqual(UpdateChannel.current(stored: "development", runningVersion: "1.3.0"), .development)
        XCTAssertEqual(UpdateChannel.current(stored: "nonsense", runningVersion: "1.3.0"), .stable)
    }

    private func releases(_ entries: [(tag: String, prerelease: Bool, feed: Bool)], draft: String? = nil) -> Data {
        let items: [[String: Any]] = entries.map {
            ["tag_name": $0.tag, "prerelease": $0.prerelease, "draft": $0.tag == draft,
             "assets": $0.feed ? [["name": "appcast.xml"], ["name": "App.dmg"]] : [["name": "App.dmg"]]]
        }
        return try! JSONSerialization.data(withJSONObject: items)
    }

    func testDevelopmentFollowsTestVersionsAndThenTheFinalOne() throws {
        var entries = [(tag: "v1.3.0-beta.7", prerelease: true, feed: true),
                       (tag: "v1.3.0-beta.10", prerelease: true, feed: true),
                       (tag: "v1.2.0", prerelease: false, feed: false)]
        XCTAssertEqual(try ReleaseSelection.newestTag(in: releases(entries), channel: .development,
                                                      requiringFeed: true), "v1.3.0-beta.10")
        entries.append((tag: "v1.3.0", prerelease: false, feed: true))
        XCTAssertEqual(try ReleaseSelection.newestTag(in: releases(entries), channel: .development,
                                                      requiringFeed: true), "v1.3.0")
    }

    func testStableWaitsForTheNextStableRelease() throws {
        var entries = [(tag: "v1.3.0-beta.7", prerelease: true, feed: true),
                       (tag: "v1.2.0", prerelease: false, feed: false)]
        XCTAssertNil(try ReleaseSelection.newestTag(in: releases(entries), channel: .stable, requiringFeed: true))
        XCTAssertEqual(try ReleaseSelection.newestTag(in: releases(entries), channel: .stable,
                                                      requiringFeed: false), "v1.2.0")
        entries.append((tag: "v1.3.0", prerelease: false, feed: true))
        XCTAssertEqual(try ReleaseSelection.newestTag(in: releases(entries), channel: .stable,
                                                      requiringFeed: true), "v1.3.0")
    }

    func testIgnoresDraftsAndReleasesMarkedAsPrerelease() throws {
        let entries = [(tag: "v2.0.0", prerelease: false, feed: true), (tag: "v1.4.0", prerelease: true, feed: true),
                       (tag: "v1.3.0", prerelease: false, feed: true), (tag: "nightly", prerelease: false, feed: true)]
        XCTAssertEqual(try ReleaseSelection.newestTag(in: releases(entries, draft: "v2.0.0"), channel: .stable,
                                                      requiringFeed: true), "v1.3.0")
    }
}
