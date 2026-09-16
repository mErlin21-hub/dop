import Foundation

package enum DebugRuntime {
    package static var enabled: Bool {
#if DEBUG
        let raw = ProcessInfo.processInfo.environment["DOPUS_DEBUG"]?.lowercased() ?? ""
        return raw == "1" || raw == "true" || raw == "yes"
#else
        return false
#endif
    }
}
