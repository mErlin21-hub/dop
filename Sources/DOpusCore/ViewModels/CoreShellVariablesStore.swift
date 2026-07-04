import Foundation

@MainActor
package final class CoreShellVariablesStore: ObservableObject {
    package static let shared = CoreShellVariablesStore()

    @Published package private(set) var variables: [String: String] = [:]

    private let userDefaults: UserDefaults
    private let udKey = "settings.shellVariables"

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

    package func set(_ name: String, to value: String) {
        let key = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !key.isEmpty else { return }
        variables[key] = value
        save()
    }

    package func remove(_ name: String) {
        variables.removeValue(forKey: name)
        save()
    }

    package func clear() {
        variables.removeAll()
        save()
    }

    package func load() {
        guard let data = userDefaults.data(forKey: udKey),
              let loaded = try? JSONDecoder().decode([String: String].self, from: data) else {
            variables = [:]
            return
        }
        variables = loaded
    }

    package func save() {
        guard let data = try? JSONEncoder().encode(variables) else { return }
        userDefaults.set(data, forKey: udKey)
    }
}
