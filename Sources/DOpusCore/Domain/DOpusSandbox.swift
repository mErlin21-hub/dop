import Foundation

/// Opt-in environment configuration for hermetically isolated sandbox and E2E runs.
/// When `DOPUS_SANDBOX_MODE=1`, DOpus avoids touching real user preferences,
/// saved pane paths, window frame autosave, and iCloud Drive settings sync.
package enum DOpusSandbox {
    package static var isEnabled: Bool {
        ProcessInfo.processInfo.environment["DOPUS_SANDBOX_MODE"] == "1"
    }

    package static var isICloudSyncDisabled: Bool {
        isEnabled || ProcessInfo.processInfo.environment["DOPUS_DISABLE_ICLOUD_SYNC"] == "1"
    }

    package static func initialPath(forPaneLabel label: String) -> String? {
        guard isEnabled else { return nil }
        let key: String
        switch label {
        case "left":
            key = "DOPUS_SANDBOX_LEFT"
        case "right":
            key = "DOPUS_SANDBOX_RIGHT"
        default:
            return nil
        }
        guard let raw = ProcessInfo.processInfo.environment[key],
              !raw.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return nil
        }
        return (raw as NSString).expandingTildeInPath
    }
}
