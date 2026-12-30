import XCTest

@testable import TetherKitNextIPC

final class ReplacedFileTests: XCTestCase {
    func testDetectsOnlyAFileThatWasReplaced() throws {
        let manager = FileManager.default
        let folder = manager.temporaryDirectory.appendingPathComponent("ReplacedFileTests-\(UUID().uuidString)")
        try manager.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? manager.removeItem(at: folder) }
        let file = folder.appendingPathComponent("tool")
        let update = folder.appendingPathComponent("update")
        try Data("old".utf8).write(to: file)

        let watched = ReplacedFile(path: file.path)
        XCTAssertFalse(watched.isReplaced)

        try Data("new".utf8).write(to: update)
        try manager.moveItem(at: file, to: folder.appendingPathComponent("previous"))
        XCTAssertFalse(watched.isReplaced, "missing for a moment is not replaced")
        try manager.moveItem(at: update, to: file)
        XCTAssertTrue(watched.isReplaced)
    }

    func testAFileThatNeverExistedIsNotReplaced() {
        XCTAssertFalse(ReplacedFile(path: "/nonexistent/tool").isReplaced)
    }
}
