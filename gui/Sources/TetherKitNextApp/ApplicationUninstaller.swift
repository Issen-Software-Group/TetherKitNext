import AppKit
import ServiceManagement
import TetherKitNextIPC

/// The app's half of a complete uninstall: login item, privacy permissions, Dock, the app itself and the user's files.
/// `AppModel.uninstallApplication()` runs it after the daemon has removed root's half (`SystemCleanup`).
@MainActor
enum ApplicationUninstaller {
    /// Every copy of the app on this Mac, previous releases included. Other volumes are left out: a mounted DMG cannot
    /// be changed, and a backup must not be.
    static func installedCopies() -> [URL] {
        var seen = Set<String>()
        let known = UninstallPlan.appIdentifiers.flatMap {
            NSWorkspace.shared.urlsForApplications(withBundleIdentifier: $0)
        }
        return ([Bundle.main.bundleURL] + known)
            .map { $0.resolvingSymlinksInPath() }
            .filter { url in
                url.pathExtension == "app" && !url.path.hasPrefix("/Volumes/")
                    && !url.path.contains("/AppTranslocation/")
                    && UninstallPlan.appIdentifiers.contains(Bundle(url: url)?.bundleIdentifier ?? "")
                    && seen.insert(url.path).inserted
            }
    }

    /// Asks once, saying what goes. An `NSAlert` and not a SwiftUI dialog: it also works from the app menu before the
    /// setup is finished, when no settings page exists.
    static func confirm(sessionRunning: Bool) -> Bool {
        let copies = installedCopies().map { ($0.path as NSString).abbreviatingWithTildeInPath }
        let alert = NSAlert()
        alert.alertStyle = .critical
        alert.messageText = L(.uninstallAppTitle)
        alert.informativeText = (sessionRunning ? L(.uninstallWhileRunningWarning) + "\n\n" : "")
            + L(.uninstallAppMessage, copies.joined(separator: "\n"))
        // No button answers to Return, so nobody uninstalls by accident.
        alert.addButton(withTitle: L(.cancel)).keyEquivalent = "\u{1b}"
        let uninstall = alert.addButton(withTitle: L(.uninstall))
        uninstall.hasDestructiveAction = true
        uninstall.keyEquivalent = ""
        return alert.runModal() == .alertSecondButtonReturn
    }

    /// Forgets the login item and every privacy permission. Before the app is deleted: tccutil only knows the
    /// identifiers of apps that exist.
    static func removeRegistrations() async {
        removeLoginItem()
        for identifier in UninstallPlan.appIdentifiers {
            await run("/usr/bin/tccutil", ["reset", "All", identifier])
        }
    }

    private static func removeLoginItem() {
        let service = SMAppService.mainApp
        if service.status == .enabled || service.status == .requiresApproval {
            try? service.unregister()
        }
    }

    /// Tells the user which copies could not be deleted.
    static func reportRemaining(_ copies: [URL]) {
        let alert = NSAlert()
        alert.messageText = L(.uninstallAppTitleLeft)
        alert.informativeText = L(.uninstallAppCopiesLeft, copies.map(\.path).joined(separator: "\n"))
        alert.addButton(withTitle: L(.ok))
        alert.runModal()
    }

    /// Deletes every copy and returns those that remain. Code already loaded keeps working until the app quits.
    static func removeCopies() async -> [URL] {
        // macOS would save the windows again for the next launch.
        for window in NSApp.windows { window.isRestorable = false }
        var remaining: [URL] = []
        for copy in installedCopies() {
            if (try? FileManager.default.removeItem(at: copy)) == nil {
                // Owned by somebody else, or protected by macOS: the Finder can ask for permission.
                _ = try? await NSWorkspace.shared.recycle([copy])
            }
            if FileManager.default.fileExists(atPath: copy.path) {
                remaining.append(copy)
            } else {
                await run("/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework"
                    + "/Support/lsregister", ["-u", copy.path])
            }
        }
        return remaining
    }

    /// Starts the script that removes the user's files once this process is gone.
    static func cleanUpAfterExit() {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/sh")
        process.arguments = ["-c", UninstallPlan.userCleanupScript, "uninstall",
                             "\(ProcessInfo.processInfo.processIdentifier)", NSHomeDirectory(),
                             userDirectory(_CS_DARWIN_USER_CACHE_DIR), userDirectory(_CS_DARWIN_USER_TEMP_DIR),
                             removeFromDock() ? "dock" : "-"] + UninstallPlan.appIdentifiers
        process.currentDirectoryURL = URL(fileURLWithPath: "/")
        process.standardInput = FileHandle.nullDevice
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        try? process.run()
    }

    /// Takes the app out of the Dock if the user kept it there. True when the Dock must be restarted to show it.
    private static func removeFromDock() -> Bool {
        let dock = "com.apple.dock" as CFString
        let key = "persistent-apps" as CFString
        guard let items = CFPreferencesCopyAppValue(key, dock) as? [Any],
              let kept = UninstallPlan.dockItems(removingAppFrom: items) else { return false }
        CFPreferencesSetAppValue(key, kept as CFArray, dock)
        return CFPreferencesAppSynchronize(dock)
    }

    /// One of the user's folders under /var/folders; empty if macOS does not say.
    private static func userDirectory(_ name: Int32) -> String {
        var buffer = [CChar](repeating: 0, count: Int(PATH_MAX))
        let length = confstr(name, &buffer, buffer.count)
        guard length > 1, length <= buffer.count else { return "" }
        return String(decoding: buffer[0..<(length - 1)].map { UInt8(bitPattern: $0) }, as: UTF8.self)
    }

    private static func run(_ executable: String, _ arguments: [String]) async {
        await Task.detached {
            let process = Process()
            process.executableURL = URL(fileURLWithPath: executable)
            process.arguments = arguments
            process.standardOutput = FileHandle.nullDevice
            process.standardError = FileHandle.nullDevice
            if (try? process.run()) != nil { process.waitUntilExit() }
        }.value
    }
}
