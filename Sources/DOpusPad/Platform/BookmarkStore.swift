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
    private var activeScopedURL: URL?

    private init() { restore() }

    /// Persist and activate a URL chosen by the system file picker.
    func accept(_ url: URL) {
        // On some picker/code paths startAccessing can fail even though the URL is
        // currently readable; never treat that as a hard failure for initial setup.
        if let previous = activeScopedURL {
            previous.stopAccessingSecurityScopedResource()
            activeScopedURL = nil
        }

        let startedScope = url.startAccessingSecurityScopedResource()
        if startedScope {
            activeScopedURL = url
        }

        rootURL = url

        let bookmarkOptions: URL.BookmarkCreationOptions = .minimalBookmark
        if let data = try? url.bookmarkData(
            options: bookmarkOptions,
            includingResourceValuesForKeys: nil,
            relativeTo: nil
        ) {
            UserDefaults.standard.set(data, forKey: udKey)
        }
    }

    private func restore() {
        guard let data = UserDefaults.standard.data(forKey: udKey) else {
            rootURL = appDocumentsURL()
            return
        }
        var stale = false
        guard let url = try? URL(
            resolvingBookmarkData: data,
            options: [],
            relativeTo: nil,
            bookmarkDataIsStale: &stale
        ) else {
            rootURL = appDocumentsURL()
            return
        }
        if stale {
            UserDefaults.standard.removeObject(forKey: udKey)
            rootURL = appDocumentsURL()
            return
        }
        if let previous = activeScopedURL {
            previous.stopAccessingSecurityScopedResource()
            activeScopedURL = nil
        }
        if url.startAccessingSecurityScopedResource() {
            activeScopedURL = url
        }
        rootURL = url
    }

    private func appDocumentsURL() -> URL? {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first
    }
}
#endif
