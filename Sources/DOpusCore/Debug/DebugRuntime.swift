import Foundation

package enum DebugRuntime {
    package static var enabled: Bool {
        let raw = ProcessInfo.processInfo.environment["DOPUS_DEBUG"]?.lowercased() ?? ""
        return raw == "1" || raw == "true" || raw == "yes"
    }
}
