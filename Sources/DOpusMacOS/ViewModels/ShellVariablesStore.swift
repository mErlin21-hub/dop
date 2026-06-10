import Foundation
import OSLog
import SwiftUI

/// Manages global shell variables available for {v:name} expansion in button/shell templates.
/// Variables are persisted to UserDefaults and synced via iCloud.
@MainActor
package final class ShellVariablesStore: ObservableObject {

    package static let shared = ShellVariablesStore()

    @Published package var variables: [String: String] = [:]

    private static let udKey = "settings.shellVariables"

    private init() {
        load()
        // Reload when iCloud pushes updated settings.
        NotificationCenter.default.addObserver(
            forName: .dopusCloudSettingsDidChange,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in self?.load() }
        }
    }

    // MARK: - Mutations

    /// Set or update a variable.
    package func set(_ name: String, to value: String) {
        let trimmed = name.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty else { return }
        
        variables[trimmed] = value.trimmingCharacters(in: .whitespaces)
        Logger.operations.info("shell variable set: \(trimmed, privacy: .public)")
        save()
    }

    /// Remove a variable.
    package func remove(_ name: String) {
        let trimmed = name.trimmingCharacters(in: .whitespaces)
        variables.removeValue(forKey: trimmed)
        Logger.operations.info("shell variable removed: \(trimmed, privacy: .public)")
        save()
    }

    /// Clear all variables.
    package func clear() {
        variables.removeAll()
        Logger.operations.info("all shell variables cleared")
        save()
    }

    // MARK: - Persistence

    private func load() {
        guard let data = UserDefaults.standard.data(forKey: Self.udKey),
              let decoded = try? JSONDecoder().decode([String: String].self, from: data) else {
            variables = [:]
            return
        }
        variables = decoded
    }

    private func save() {
        guard let encoded = try? JSONEncoder().encode(variables) else { return }
        UserDefaults.standard.set(encoded, forKey: Self.udKey)
        // Notify other devices via iCloud (via SettingsSyncService)
        NotificationCenter.default.post(name: NSNotification.Name("dopus.cloudSettingsDidChange"), object: nil)
    }
}
