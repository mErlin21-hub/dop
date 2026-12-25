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
    nonisolated(unsafe) private var cloudObserver: (any NSObjectProtocol)?

    // MARK: - Init

    init() {
        bindings = Self.loadOrDefaults(storageKey: "settings.keyBindings")
        cloudObserver = NotificationCenter.default.addObserver(
            forName: .dopusCloudSettingsDidChange,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self else { return }
                self.bindings = Self.loadOrDefaults(storageKey: self.storageKey)
            }
        }
    }

    deinit {
        if let obs = cloudObserver {
            NotificationCenter.default.removeObserver(obs)
        }
    }

    // MARK: - Reserved shortcuts

    static func isReserved(_ binding: KeyBinding) -> Bool {
        let stripped: NSEvent.ModifierFlags = [.function, .numericPad, .capsLock]
        let mods = NSEvent.ModifierFlags(rawValue: binding.modifiers)
            .intersection(.deviceIndependentFlagsMask)
            .subtracting(stripped)
        // Bare Tab and Esc are reserved.
        if (binding.keyCode == 48 || binding.keyCode == 53) && mods.isEmpty { return true }
        // ⇧Space (calculate folder sizes).
        if binding.keyCode == 49 && mods == .shift { return true }
        // ⌘ shortcuts reserved by app windows/menus.
        if mods == .command {
            let reservedCommandKeyCodes: Set<UInt16> = [
                17, // T (new tab)
                13, // W (close tab/window)
                11, // B (Favorites sidebar)
                38, // J (Directory Hotlist)
                40, // K (Browse Network)
                2,  // D (Compare & Sync Panes)
                34, // I (Get Info)
                43, // , (Settings)
                18, 19, 20, 21, 23, 22, 26, 28, 25 // 1–9 (switch tabs)
            ]
            if reservedCommandKeyCodes.contains(binding.keyCode) {
                return true
            }
        }
        // ⌘⇧ shortcuts reserved by app menus.
        if mods == [.command, .shift] {
            let reservedCommandShiftKeyCodes: Set<UInt16> = [
                47, // . (Show Hidden Files)
                11, // B (Branch View)
                37, // L (Command Bar)
                15, // R (Batch Rename)
                44  // / (Help)
            ]
            if reservedCommandShiftKeyCodes.contains(binding.keyCode) {
                return true
            }
        }
        return false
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
    /// Returns false if the binding is reserved by the app.
    @discardableResult
    func setBinding(_ binding: KeyBinding?, for command: PaneCommand) -> Bool {
        if let binding {
            guard !Self.isReserved(binding) else { return false }
            for cmd in PaneCommand.allCases where cmd != command {
                if bindings[cmd] == binding { bindings.removeValue(forKey: cmd) }
            }
            bindings[command] = binding
        } else {
            bindings.removeValue(forKey: command)
        }
        save()
        return true
    }

    /// Reset all commands to their shipping defaults.
    func resetToDefaults() {
        bindings = Self.buildDefaults()
        UserDefaults.standard.removeObject(forKey: storageKey)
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
