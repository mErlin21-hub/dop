import Foundation

@MainActor
package final class CoreFileTypeRulesStore: ObservableObject {
    package static let shared = CoreFileTypeRulesStore()

    @Published package private(set) var rules: [FileTypeRule] = []

    private let userDefaults: UserDefaults
    private let udKey = "settings.fileTypeRules"

    package init(userDefaults: UserDefaults = .standard) {
        self.userDefaults = userDefaults
        load()
        NotificationCenter.default.addObserver(
            forName: .dopusCloudSettingsDidChange,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in self?.load() }
        }
    }

    package func addRule(_ rule: FileTypeRule) {
        rules.append(rule)
        save()
    }

    package func addExtensionRule(name: String, `extension`: String, action: FileTypeAction) {
        let ext = `extension`
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
            .trimmingCharacters(in: CharacterSet(charactersIn: "."))
        guard !ext.isEmpty else { return }

        let trimmedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let effectiveName = trimmedName.isEmpty ? "*.\(ext)" : trimmedName

        let nextPriority = (rules.map(\.priority).max() ?? -1) + 1
        let rule = FileTypeRule(
            name: effectiveName,
            conditions: [.hasExtension(ext)],
            action: action,
            priority: nextPriority,
            isEnabled: true
        )
        rules.append(rule)
        save()
    }

    package func remove(id: UUID) {
        rules.removeAll { $0.id == id }
        save()
    }

    package func setEnabled(id: UUID, enabled: Bool) {
        guard let idx = rules.firstIndex(where: { $0.id == id }) else { return }
        rules[idx].isEnabled = enabled
        save()
    }

    package func move(fromOffsets source: IndexSet, toOffset destination: Int) {
        let moving = source.map { rules[$0] }
        var result = rules.enumerated()
            .filter { !source.contains($0.offset) }
            .map { $0.element }
        let adjustedDest = destination - source.filter { $0 < destination }.count
        result.insert(contentsOf: moving, at: min(adjustedDest, result.count))

        for index in result.indices {
            result[index].priority = (result.count - 1) - index
        }

        rules = result
        save()
    }

    package func load() {
        guard let data = userDefaults.data(forKey: udKey),
              let loaded = try? JSONDecoder().decode([FileTypeRule].self, from: data) else {
            rules = []
            return
        }
        rules = loaded.sorted { $0.priority > $1.priority }
    }

    package func save() {
        guard let data = try? JSONEncoder().encode(rules) else { return }
        userDefaults.set(data, forKey: udKey)
    }
}
