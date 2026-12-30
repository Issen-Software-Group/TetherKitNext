import XCTest

@testable import TetherKitNextUIModel

final class PreferencesMigrationTests: XCTestCase {
    private let defaults = UserDefaults.standard
    private var previous = ""
    private var current = ""

    override func setUp() {
        previous = "PreferencesMigrationTests.previous.\(UUID().uuidString)"
        current = "PreferencesMigrationTests.current.\(UUID().uuidString)"
    }

    override func tearDown() {
        defaults.removePersistentDomain(forName: previous)
        defaults.removePersistentDomain(forName: current)
    }

    func testCopiesSettingsAndKeepsThePreviousDomain() {
        defaults.setPersistentDomain(["autoConnectEnabled": true, "language": "es"], forName: previous)
        // AppKit may already have written its own keys for the new identifier.
        defaults.setPersistentDomain(["NSStatusItem Visible Item-0": true], forName: current)

        XCTAssertTrue(PreferencesMigration.run(from: previous, to: current))
        let result = defaults.persistentDomain(forName: current)
        XCTAssertEqual(result?["language"] as? String, "es")
        XCTAssertEqual(result?["autoConnectEnabled"] as? Bool, true)
        XCTAssertEqual(result?["NSStatusItem Visible Item-0"] as? Bool, true)
        XCTAssertEqual(defaults.persistentDomain(forName: previous)?["language"] as? String, "es")
    }

    func testNeverOverwritesNewerSettings() {
        defaults.setPersistentDomain(["language": "es"], forName: previous)
        defaults.setPersistentDomain(["language": "de"], forName: current)
        XCTAssertFalse(PreferencesMigration.run(from: previous, to: current))
        XCTAssertEqual(defaults.persistentDomain(forName: current)?["language"] as? String, "de")
    }

    func testNewInstallHasNothingToCopy() {
        XCTAssertFalse(PreferencesMigration.run(from: previous, to: current))
        XCTAssertNil(defaults.persistentDomain(forName: current)?["language"])
    }

    func testSystemKeysDoNotMakeAnExistingInstall() {
        XCTAssertFalse(PreferencesMigration.indicatesExistingInstall(nil))
        XCTAssertFalse(PreferencesMigration.indicatesExistingInstall([:]))
        // Written by AppKit and Sparkle during the first launch, before the check runs.
        XCTAssertFalse(PreferencesMigration.indicatesExistingInstall([
            "NSStatusItem Preferred Position Item-0": 812,
            "NSWindow Frame TetherKitNextMainWindow": "0 0 1000 720",
            "SUHasLaunchedBefore": true,
            "AppleLanguages": ["en"],
        ]))
        XCTAssertTrue(PreferencesMigration.indicatesExistingInstall([
            "NSStatusItem Visible Item-0": true,
            "TetherKitNextLanguagePreference": "en",
        ]))
    }
}
