import Foundation

/// What a complete uninstall removes, shared by the app (the user's files) and the daemon (root's files).
///
/// Only names that belong to this app are listed: its identifiers, spelled out, and its executables. Nothing is
/// ever matched by a loose search, so another product whose name merely starts the same is never touched.
public enum UninstallPlan {
    /// The app's bundle identifiers, current and previous.
    public static let appIdentifiers = [HelperConstants.appBundleIdentifier,
                                        HelperConstants.Previous.appBundleIdentifier]

    /// The daemon's identifiers, current and previous.
    public static let daemonIdentifiers = [HelperConstants.machServiceName, HelperConstants.Previous.daemonLabel]

    /// The installer receipts of this app among all receipts (`pkgutil --pkgs`). The DMG leaves none; a package
    /// made by somebody who deploys the app does.
    public static func receipts(in listing: String) -> [String] {
        listing.split(whereSeparator: \.isNewline).map(String.init).filter { receipt in
            (appIdentifiers + daemonIdentifiers).contains { receipt == $0 || receipt.hasPrefix($0 + ".") }
        }
    }

    /// Whether a file in a DiagnosticReports folder is a crash or resource report of this app.
    public static func isReport(_ fileName: String) -> Bool {
        ["TetherKitNext-", "TetherKitNext_", "tetherkitnext-helper", "tetherkitnext-cli"]
            .contains { fileName.hasPrefix($0) }
    }

    /// The `feth` interface whose DHCP lease a file holds (`feth0.plist`), nil for any other file.
    public static func leaseInterface(_ fileName: String) -> String? {
        guard fileName.range(of: "^feth[0-9]+\\.plist$", options: .regularExpression) != nil else { return nil }
        return String(fileName.dropLast(".plist".count))
    }

    /// The Dock's list of kept apps without this one. Nil when it is not there, so the Dock is left alone.
    public static func dockItems(removingAppFrom items: [Any]) -> [Any]? {
        let kept = items.filter { item in
            let tile = (item as? [String: Any])?["tile-data"] as? [String: Any]
            guard let identifier = tile?["bundle-identifier"] as? String else { return true }
            return !appIdentifiers.contains(identifier)
        }
        return kept.count == items.count ? nil : kept
    }

    /// Removes the user's files once the app has quit. A running app writes its preferences, caches and window state
    /// again on its way out, so this cannot be done from inside it.
    ///
    /// Arguments: the app's process ID, the home folder, the user's cache and temporary folders under /var/folders,
    /// `dock` to restart the Dock (anything else leaves it alone), then the bundle identifiers.
    public static let userCleanupScript = #"""
    pid=$1; home=$2; caches=${3%/}; temporary=${4%/}; dock=$5
    shift 5
    case $home in /?*) ;; *) exit 1 ;; esac
    tries=0
    while kill -0 "$pid" 2>/dev/null && [ "$tries" -lt 150 ]; do sleep 0.2; tries=$((tries + 1)); done

    library="$home/Library"
    recents="$library/Application Support/com.apple.sharedfilelist"
    recents="$recents/com.apple.LSSharedFileList.ApplicationRecentDocuments"
    for id in "$@"; do
      case $id in *[!A-Za-z0-9.-]*) continue ;; com.?*.?*) ;; *) continue ;; esac
      # Through the preferences service first: it would write the file again from memory.
      defaults delete "$id" >/dev/null 2>&1
      defaults -currentHost delete "$id" >/dev/null 2>&1
      rm -rf -- "$library/Preferences/$id.plist" "$library/Preferences/ByHost/$id."*.plist \
        "$library/Caches/$id" "$library/HTTPStorages/$id" "$library/HTTPStorages/$id.binarycookies" \
        "$library/Cookies/$id.binarycookies" "$library/WebKit/$id" "$library/Logs/$id" \
        "$library/Application Support/$id" "$library/Application Scripts/$id" "$library/Containers/$id" \
        "$library/Saved Application State/$id.savedState" \
        "$recents/$id".sfl*
      case $caches in /?*) rm -rf -- "${caches:?}/$id" ;; esac
      case $temporary in /?*) rm -rf -- "${temporary:?}/$id" ;; esac
    done
    rm -rf -- "$library/Application Support/TetherKitNext" "$library/Caches/TetherKitNext" \
      "$library/Logs/TetherKitNext" \
      "$library/Application Support/CrashReporter/TetherKitNext_"*
    for reports in "$library/Logs/DiagnosticReports" "$library/Logs/DiagnosticReports/Retired"; do
      rm -f -- "$reports/TetherKitNext-"* "$reports/TetherKitNext_"* "$reports/tetherkitnext-cli"*
    done
    if [ "$dock" = dock ]; then killall Dock >/dev/null 2>&1; fi
    exit 0
    """#
}
