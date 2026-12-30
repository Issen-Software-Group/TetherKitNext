import XCTest

@testable import TetherKitNextIPC

final class UninstallPlanTests: XCTestCase {
    func testReceiptsAreOnlyOurs() {
        let listing = """
        com.apple.pkg.CLTools_Executables
        com.issensoftware.tetherkitnext
        com.issensoftware.tetherkitnext.pkg
        com.issensoftware.tetherkitnextpro
        com.issensoftware.other
        com.tetherkitnext.app.pkg
        com.tetherkit.helper
        """
        XCTAssertEqual(UninstallPlan.receipts(in: listing),
                       ["com.issensoftware.tetherkitnext", "com.issensoftware.tetherkitnext.pkg",
                        "com.tetherkitnext.app.pkg"])
    }

    func testReportsAndLeases() {
        XCTAssertTrue(UninstallPlan.isReport("TetherKitNext-2026-12-29-101500.ips"))
        XCTAssertTrue(UninstallPlan.isReport("tetherkitnext-helper-2026-12-29.ips"))
        XCTAssertFalse(UninstallPlan.isReport("TetherKit-2026-12-29-101500.ips"))
        XCTAssertFalse(UninstallPlan.isReport("Safari-2026-12-29.ips"))
        XCTAssertEqual(UninstallPlan.leaseInterface("feth12.plist"), "feth12")
        for name in ["en0.plist", "feth.plist", "feth0.plist.bak", "../feth0.plist"] {
            XCTAssertNil(UninstallPlan.leaseInterface(name), name)
        }
    }

    func testDockKeepsEverythingElse() {
        func tile(_ identifier: String) -> [String: Any] { ["tile-data": ["bundle-identifier": identifier]] }
        let others: [Any] = [tile("com.apple.Safari"), ["tile-type": "spacer-tile"]]
        XCTAssertNil(UninstallPlan.dockItems(removingAppFrom: others))
        let withApp = others + [tile("com.issensoftware.tetherkitnext")]
        XCTAssertEqual(UninstallPlan.dockItems(removingAppFrom: withApp)?.count, 2)
    }

    /// Runs the real script on a home folder made for the test.
    func testUserCleanupRemovesOnlyOurFiles() throws {
        let manager = FileManager.default
        let root = manager.temporaryDirectory.appendingPathComponent("uninstall test \(UUID().uuidString)")
        defer { try? manager.removeItem(at: root) }
        // An identifier of its own, so the preferences service of the Mac running the test is not touched.
        let identifier = "com.example.uninstall-test"
        let ours = ["home/Library/Preferences/\(identifier).plist",
                    "home/Library/Preferences/ByHost/\(identifier).A1.plist",
                    "home/Library/Caches/\(identifier)/Cache.db",
                    "home/Library/HTTPStorages/\(identifier)/httpstorages.sqlite",
                    "home/Library/Containers/\(identifier)/x",
                    "home/Library/Application Support/\(identifier)/x",
                    "home/Library/Saved Application State/\(identifier).savedState/windows.plist",
                    "home/Library/Logs/DiagnosticReports/TetherKitNext-2026-12-29.ips",
                    "cache/\(identifier)/x",
                    "temporary/\(identifier)/x"]
        let theirs = ["home/Library/Preferences/\(identifier)2.plist", "home/Library/Caches/com.example.other/x",
                      "home/Library/Logs/DiagnosticReports/TetherKit-2026-12-29.ips", "home/Documents/TetherKitNext.txt",
                      "cache/com.example.other/x", "temporary/x"]
        for path in ours + theirs {
            let url = root.appendingPathComponent(path)
            try manager.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            try Data().write(to: url)
        }

        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/sh")
        process.arguments = ["-c", UninstallPlan.userCleanupScript, "uninstall", "999999",
                             root.appendingPathComponent("home").path,
                             root.appendingPathComponent("cache").path + "/",
                             root.appendingPathComponent("temporary").path + "/", "-",
                             identifier, "", "*", "com.a/../b"]
        try process.run()
        process.waitUntilExit()

        XCTAssertEqual(process.terminationStatus, 0)
        for path in ours {
            XCTAssertFalse(manager.fileExists(atPath: root.appendingPathComponent(path).path), path)
        }
        for path in theirs {
            XCTAssertTrue(manager.fileExists(atPath: root.appendingPathComponent(path).path), path)
        }
    }
}
