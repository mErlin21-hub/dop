import DOpusCore
import AppKit
import Foundation

/// Manages the current keyboard bindings for all PaneCommands.
/// Persists only overrides from defaults; new commands always ship with their
/// default binding until the user customises them.
@MainActor
final class KeyBindingsStore: ObservableObject {
    @MainActor static let shared = KeyBindingsStore()

    private let storageKey = "settings.keyBindings"

    /// nil value means "no binding set" for that command.
    @Published private(set) var bindings: [PaneCommand: KeyBinding]

    // MARK: - Init

    init() {
        bindings = Self.loadOrDefaults(storageKey: "settings.keyBindings")
    }

    // MARK: - Lookup

    /// Returns the first command whose binding matches the given event, or nil.
    func command(for event: NSEvent) -> PaneCommand? {
        for cmd in PaneCommand.allCases {
            if let b = bindings[cmd], b.matches(event) { return cmd }
        }
        return nil
    }

    // MARK: - Mutation

    /// Assign (or clear with nil) a binding for a command.
    /// Clears any other command that currently uses the same binding.
    func setBinding(_ binding: KeyBinding?, for command: PaneCommand) {
        if let binding {
            for cmd in PaneCommand.allCases where cmd != command {
                if bindings[cmd] == binding { bindings.removeValue(forKey: cmd) }
            }
            bindings[command] = binding
        } else {
            bindings.removeValue(forKey: command)
        }
        save()
    }

    /// Reset all commands to their shipping defaults.
    func resetToDefaults() {
        bindings = Self.buildDefaults()
        UserDefaults.standard.removeObject(forKey: storageKey)
        objectWillChange.send()
    }

    // MARK: - Persistence

    private static func loadOrDefaults(storageKey: String) -> [PaneCommand: KeyBinding] {
        var result = buildDefaults()

        guard let data = UserDefaults.standard.data(forKey: storageKey),
              let saved = try? JSONDecoder().decode([StoredEntry].self, from: data)
        else { return result }

        for entry in saved {
            guard let cmd = PaneCommand(rawValue: entry.command) else { continue }
            if let kc = entry.keyCode, let mod = entry.modifiers {
                result[cmd] = KeyBinding(keyCode: kc, modifiers: mod)
            } else {
                result.removeValue(forKey: cmd)   // intentionally cleared
            }
        }
        return result
    }

    private static func buildDefaults() -> [PaneCommand: KeyBinding] {
        var d = [PaneCommand: KeyBinding]()
        for cmd in PaneCommand.allCases {
            if let b = cmd.defaultBinding { d[cmd] = b }
        }
        return d
    }

    private func save() {
        var entries = [StoredEntry]()
        for cmd in PaneCommand.allCases {
            let current  = bindings[cmd]        // nil = no binding
            let def      = cmd.defaultBinding   // nil = no default
            if current == def { continue }      // matches default → nothing to store
            if let b = current {
                entries.append(StoredEntry(command: cmd.rawValue, keyCode: b.keyCode, modifiers: b.modifiers))
            } else {
                entries.append(StoredEntry(command: cmd.rawValue, keyCode: nil, modifiers: nil))
            }
        }
        if entries.isEmpty {
            UserDefaults.standard.removeObject(forKey: storageKey)
            return
        }
        if let data = try? JSONEncoder().encode(entries) {
            UserDefaults.standard.set(data, forKey: storageKey)
        }
    }

    // MARK: - Codable helper

    private struct StoredEntry: Codable {
        let command:   String
        let keyCode:   UInt16?   // nil = explicitly cleared
        let modifiers: UInt?
    }
}
