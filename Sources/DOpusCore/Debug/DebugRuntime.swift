import Foundation

package enum DebugRuntime {
    package static var enabled: Bool {
#if DEBUG
        let raw = ProcessInfo.processInfo.environment["DOPUS_DEBUG"]?.lowercased() ?? ""
        if raw == "1" || raw == "true" || raw == "yes" {
            return true
        }
        return UserDefaults.standard.bool(forKey: "settings.enableDebugOnLaunch")
#else
        return false
#endif
    }
}
