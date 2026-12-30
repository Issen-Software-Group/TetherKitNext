import Darwin
import Foundation
import SystemConfiguration
import TetherKitNextCore
import TetherKitNextIPC

/// Root's half of a complete uninstall: everything outside the user's home folder except the app itself, which the
/// app deletes after unregistering this daemon.
///
/// Runs with no session left. The paths are fixed or built from this app's own identifiers (`UninstallPlan`); nothing
/// comes from the caller.
enum SystemCleanup {
    enum Failure: LocalizedError {
        /// A `sudo tetherkitnext-cli` session still owns an interface. Destroying it would cut its connection.
        case commandLineSessionRunning
        case networkServiceLeft

        var errorDescription: String? {
            switch self {
            case .commandLineSessionRunning: return L(.uninstallCommandLineRunning)
            case .networkServiceLeft: return L(.uninstallNetworkServiceLeft)
            }
        }
    }

    static func removeEverything() throws {
        // Interfaces and network services first: the only leftovers that would affect the Mac, and the only steps that
        // can refuse. Interfaces created by anything else are not in our registry and stay.
        _ = try TetherKitNextLibrary.cleanupOrphanInterfaces()
        let registry = HelperConstants.interfaceRegistryPath
        if let entries = try? String(contentsOfFile: registry, encoding: .utf8),
           !entries.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            throw Failure.commandLineSessionRunning
        }
        guard !hasManagedNetworkService() else { throw Failure.networkServiceLeft }
        try? FileManager.default.removeItem(atPath: registry)

        // Something else may occupy the path; then it is not ours to remove.
        do { try CommandLineToolLink.uninstall() } catch CommandLineToolLink.Failure.occupied { /* not ours */ }

        for receipt in UninstallPlan.receipts(in: Subprocess.output("/usr/sbin/pkgutil", ["--pkgs"])) {
            _ = Subprocess.run("/usr/sbin/pkgutil", ["--forget", receipt])
        }
        removeFiles()
    }

    /// Whether a network service of ours is still in System Settings › Network. The library only logs a failure to
    /// remove one, which is not enough here.
    private static func hasManagedNetworkService() -> Bool {
        guard let preferences = SCPreferencesCreate(nil, "TetherKitNext" as CFString, nil),
              let services = SCNetworkServiceCopyAll(preferences) as? [SCNetworkService] else { return false }
        return services.contains { service in
            guard let name = SCNetworkServiceGetName(service) as String?, name.hasPrefix("TetherKitNext ("),
                  let interface = SCNetworkServiceGetInterface(service),
                  let device = SCNetworkInterfaceGetBSDName(interface) as String? else { return false }
            return device.hasPrefix("feth")
        }
    }

    /// Files macOS keeps for the daemon and the app outside the home folder. Best effort: most do not exist.
    private static func removeFiles() {
        let fileManager = FileManager.default
        // The log that launchd writes for this daemon (StandardErrorPath in its plist).
        var paths = [HelperConstants.logPath]
        for identifier in UninstallPlan.daemonIdentifiers + UninstallPlan.appIdentifiers {
            for library in ["/var/root/Library", "/Library"] {
                paths += ["\(library)/Preferences/\(identifier).plist", "\(library)/Caches/\(identifier)",
                          "\(library)/HTTPStorages/\(identifier)", "\(library)/Application Support/\(identifier)",
                          "\(library)/Logs/\(identifier)"]
            }
        }
        for reports in ["/Library/Logs/DiagnosticReports", "/Library/Logs/DiagnosticReports/Retired"] {
            let names = (try? fileManager.contentsOfDirectory(atPath: reports)) ?? []
            paths += names.filter(UninstallPlan.isReport).map { "\(reports)/\($0)" }
        }
        // DHCP leases of interfaces that no longer exist; a feth still present belongs to something else.
        let leases = "/var/db/dhcpclient/leases"
        for name in (try? fileManager.contentsOfDirectory(atPath: leases)) ?? [] {
            if let interface = UninstallPlan.leaseInterface(name), if_nametoindex(interface) == 0 {
                paths.append("\(leases)/\(name)")
            }
        }
        for path in paths {
            try? fileManager.removeItem(atPath: path)
        }
    }
}

/// Runs a system tool by absolute path with a minimal environment.
enum Subprocess {
    /// The exit status, or -1 when it could not be started.
    static func run(_ executable: String, _ arguments: [String]) -> Int32 {
        launch(executable, arguments, output: FileHandle.nullDevice)?.terminationStatus ?? -1
    }

    static func output(_ executable: String, _ arguments: [String]) -> String {
        let pipe = Pipe()
        let process = configured(executable, arguments, output: pipe)
        guard (try? process.run()) != nil else { return "" }
        let data = pipe.fileHandleForReading.readDataToEndOfFile()  // before waiting, or a full pipe blocks it
        process.waitUntilExit()
        return String(decoding: data, as: UTF8.self)
    }

    private static func launch(_ executable: String, _ arguments: [String], output: Any) -> Process? {
        let process = configured(executable, arguments, output: output)
        guard (try? process.run()) != nil else { return nil }
        process.waitUntilExit()
        return process
    }

    private static func configured(_ executable: String, _ arguments: [String], output: Any) -> Process {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: executable)
        process.arguments = arguments
        process.environment = ["PATH": "/usr/bin:/bin:/usr/sbin:/sbin"]
        process.standardOutput = output
        process.standardError = FileHandle.nullDevice
        return process
    }
}
