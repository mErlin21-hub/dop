import Foundation

/// Watches a single directory for filesystem changes using a vnode dispatch source.
///
/// Each `PaneViewModel` owns one `WatcherActor`. Calling `watch(_:onChange:)` replaces
/// any previous watch. The actor is intentionally simple: it holds at most one active
/// source at a time, matching the one-directory-per-pane model.
actor WatcherActor {

    private var currentSource: DispatchSourceFileSystemObject?

    // MARK: - Public API

    /// Start watching `url`. `onChange` is called on an unspecified background queue
    /// whenever directory contents change (add, remove, rename) or the directory itself
    /// is deleted/renamed. Replaces any previous watch.
    func watch(_ url: URL, onChange: @Sendable @escaping () -> Void) {
        stopCurrent()

        // O_EVTONLY: open for events only — does not prevent the item from being deleted.
        let fd = open(url.path, O_EVTONLY)
        guard fd >= 0 else { return }

        let source = DispatchSource.makeFileSystemObjectSource(
            fileDescriptor: fd,
            eventMask: [.write, .delete, .rename],
            queue: .global(qos: .utility)
        )
        source.setEventHandler { onChange() }
        source.setCancelHandler { close(fd) }
        source.resume()

        currentSource = source
    }

    /// Stop the current watch (if any).
    func stop() {
        stopCurrent()
    }

    // MARK: - Private

    private func stopCurrent() {
        currentSource?.cancel()
        currentSource = nil
    }

    deinit {
        currentSource?.cancel()
    }
}
