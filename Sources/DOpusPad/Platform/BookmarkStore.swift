#if canImport(UIKit)
import SwiftUI
import DOpusCore

/// Manages a security-scoped bookmark so DOpusPad can access arbitrary directories.
/// The user grants folder access once; the bookmark is persisted and reloaded on launch.
@MainActor
final class BookmarkStore: ObservableObject {
    static let shared = BookmarkStore()

    @Published private(set) var rootURL: URL?
    private let udKey = "pad.bookmarkedRoot"

    private init() { restore() }

    /// Persist and activate a URL chosen by the system file picker.
    func accept(_ url: URL) {
        guard url.startAccessingSecurityScopedResource() else { return }
        rootURL = url
        if let data = try? url.bookmarkData(
            options: .minimalBookmark,
            includingResourceValuesForKeys: nil,
            relativeTo: nil
        ) {
            UserDefaults.standard.set(data, forKey: udKey)
        }
    }

    private func restore() {
        guard let data = UserDefaults.standard.data(forKey: udKey) else { return }
        var stale = false
        guard let url = try? URL(
            resolvingBookmarkData: data,
            options: [],
            relativeTo: nil,
            bookmarkDataIsStale: &stale
        ) else { return }
        if stale {
            UserDefaults.standard.removeObject(forKey: udKey)
            return
        }
        guard url.startAccessingSecurityScopedResource() else { return }
        rootURL = url
    }
}
#endif
