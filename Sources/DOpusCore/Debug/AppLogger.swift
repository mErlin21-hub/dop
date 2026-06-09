import OSLog

/// Shared `Logger` instances for every subsystem in DOpus.
///
/// Usage: `Logger.navigation.info("navigated to \(url.path, privacy: .public)")`
///
/// Watch in Terminal:
///   log stream --predicate 'subsystem == "com.rvandlik.dopus"' --level debug
///
/// Filter by category:
///   log stream --predicate 'subsystem == "com.rvandlik.dopus" AND category == "sync"' --level debug
package extension Logger {
    private static let subsystem = "com.rvandlik.dopus"

    /// Pane navigation — directory loads, back/forward, path changes.
    package static let navigation  = Logger(subsystem: subsystem, category: "navigation")

    /// File system operations — copy, move, delete, rename, mkdir.
    package static let fileSystem  = Logger(subsystem: subsystem, category: "file-system")

    /// FSEvents directory watcher — watch start/stop, change notifications.
    package static let watcher     = Logger(subsystem: subsystem, category: "watcher")

    /// iCloud settings sync — import, export, file watcher events.
    package static let sync        = Logger(subsystem: subsystem, category: "sync")

    /// Operations queue — queued, running, completed, failed, cancelled.
    package static let operations  = Logger(subsystem: subsystem, category: "operations")

    /// Debug bridge TCP server — connections, commands, state dumps.
    package static let debugBridge = Logger(subsystem: subsystem, category: "debug-bridge")
}
