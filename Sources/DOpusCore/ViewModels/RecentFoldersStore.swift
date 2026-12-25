import Foundation

/// Persists recently visited directory paths (MRU, max 20) for the Directory Hotlist (`⌘J`).
@MainActor
package final class RecentFoldersStore: ObservableObject {
    package static let shared = RecentFoldersStore()

    package static let maxEntries = 20

    @Published package private(set) var paths: [String] = []

    private let userDefaults: UserDefaults
    private let udKey = "settings.recentFolders"

    package init(userDefaults: UserDefaults = .standard) {
        self.userDefaults = userDefaults
        self.paths = userDefaults.stringArray(forKey: udKey) ?? []
    }

    package func record(path: String) {
        let trimmed = path.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        let standardized = URL(fileURLWithPath: trimmed).standardizedFileURL.path
        var updated = paths.filter { $0 != standardized }
        updated.insert(standardized, at: 0)
        if updated.count > Self.maxEntries {
            updated = Array(updated.prefix(Self.maxEntries))
        }
        guard updated != paths else { return }
        paths = updated
        if DOpusSandbox.isEnabled && userDefaults === UserDefaults.standard {
            return
        }
        userDefaults.set(updated, forKey: udKey)
    }

    package func clear() {
        paths = []
        if DOpusSandbox.isEnabled && userDefaults === UserDefaults.standard {
            return
        }
        userDefaults.removeObject(forKey: udKey)
    }
}
