import Foundation
import OSLog

/// Watches a single directory for filesystem changes using a vnode dispatch source.
///
/// Each `PaneViewModel` owns one `WatcherActor`. Calling `watch(_:onChange:)` replaces
/// any previous watch. The actor is intentionally simple: it holds at most one active
/// source at a time, matching the one-directory-per-pane model.
package actor WatcherActor {

    private var currentSource: DispatchSourceFileSystemObject?

    // MARK: - Public API

    /// Start watching `url`. `onChange` is called on an unspecified background queue
    /// whenever directory contents change (add, remove, rename) or the directory itself
    /// is deleted/renamed. Replaces any previous watch.
    package func watch(_ url: URL, onChange: @Sendable @escaping () -> Void) {
        stopCurrent()
        Logger.watcher.info("watching \(url.path, privacy: .public)")

        // O_EVTONLY: open for events only — does not prevent the item from being deleted.
        let fd = open(url.path, O_EVTONLY)
        guard fd >= 0 else {
            Logger.watcher.error("open(O_EVTONLY) failed for \(url.path, privacy: .public)")
            return
        }

        let source = DispatchSource.makeFileSystemObjectSource(
            fileDescriptor: fd,
            eventMask: [.write, .delete, .rename],
            queue: .global(qos: .utility)
        )
        let path = url.path
        source.setEventHandler { [weak source] in
            guard let source, !source.isCancelled else { return }
            Logger.watcher.info("change detected: \(path, privacy: .public)")
            onChange()
        }
        source.setCancelHandler { close(fd) }
        source.resume()

        currentSource = source
    }

    /// Stop the current watch (if any).
    package func stop() {
        stopCurrent()
    }

    // MARK: - Private

    private func stopCurrent() {
        guard currentSource != nil else { return }
        Logger.watcher.info("stopped watch")
        currentSource?.cancel()
        currentSource = nil
    }

    deinit {
        currentSource?.cancel()
    }
}
