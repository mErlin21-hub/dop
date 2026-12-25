import Foundation

package struct Favorite: Codable, Identifiable, Hashable {
    package var id: UUID = UUID()
    package var name: String
    package var path: String
}

@MainActor
package final class FavoritesStore: ObservableObject {
    package static let shared = FavoritesStore()

    @Published package private(set) var favorites: [Favorite] = []

    private let udKey = "settings.favorites"

    private init() {
        load()
        // Reload when iCloud pushes updated settings from another machine.
        NotificationCenter.default.addObserver(
            forName: .dopusCloudSettingsDidChange,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in self?.load() }
        }
    }

    package func add(path: String) {
        let trimmed = path.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        let expanded = (trimmed as NSString).expandingTildeInPath
        let standardized = URL(fileURLWithPath: expanded).standardizedFileURL.path
        guard !favorites.contains(where: { $0.path == standardized }) else { return }
        let raw = URL(fileURLWithPath: standardized).lastPathComponent
        let name = raw.isEmpty ? standardized : raw
        favorites.append(Favorite(name: name, path: standardized))
        save()
    }

    package func remove(id: UUID) {
        favorites.removeAll { $0.id == id }
        save()
    }

    package func rename(id: UUID, to newName: String) {
        let trimmed = newName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        guard let idx = favorites.firstIndex(where: { $0.id == id }) else { return }
        favorites[idx].name = trimmed
        save()
    }

    package func move(fromOffsets source: IndexSet, toOffset destination: Int) {
        // Manual implementation (Array.move(fromOffsets:toOffset:) requires SwiftUI)
        let moving = source.map { favorites[$0] }
        var result = favorites.enumerated()
            .filter { !source.contains($0.offset) }
            .map { $0.element }
        let adjustedDest = destination - source.filter { $0 < destination }.count
        let clampedDest = max(0, min(adjustedDest, result.count))
        result.insert(contentsOf: moving, at: clampedDest)
        favorites = result
        save()
    }

    private func save() {
        guard let data = try? JSONEncoder().encode(favorites) else { return }
        UserDefaults.standard.set(data, forKey: udKey)
    }

    private func load() {
        guard let data = UserDefaults.standard.data(forKey: udKey),
              let loaded = try? JSONDecoder().decode([Favorite].self, from: data) else {
            favorites = []
            return
        }
        favorites = loaded
    }
}
