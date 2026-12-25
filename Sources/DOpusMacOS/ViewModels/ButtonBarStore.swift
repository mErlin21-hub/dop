import DOpusCore
import AppKit
import Foundation
import OSLog
import SwiftUI

// ButtonSlot data model lives in DOpusCore/Domain/Models/ButtonSlot.swift

// MARK: - Color helpers

extension Color {
    /// Initialise from a CSS-style "#RRGGBB" or "#RRGGBBAA" hex string.
    init?(hex: String) {
        var str = hex
        if str.hasPrefix("#") { str = String(str.dropFirst()) }
        guard str.count == 6 || str.count == 8,
              let value = UInt64(str, radix: 16) else { return nil }
        if str.count == 6 {
            self = Color(
                red:   Double((value >> 16) & 0xFF) / 255,
                green: Double((value >>  8) & 0xFF) / 255,
                blue:  Double( value        & 0xFF) / 255
            )
        } else {
            self = Color(
                red:     Double((value >> 24) & 0xFF) / 255,
                green:   Double((value >> 16) & 0xFF) / 255,
                blue:    Double((value >>  8) & 0xFF) / 255,
                opacity: Double( value        & 0xFF) / 255
            )
        }
    }

    /// Return a "#RRGGBB" string (ignores opacity).
    func hexString() -> String? {
        guard let ns = NSColor(self).usingColorSpace(.sRGB) else { return nil }
        let r = min(255, max(0, Int((ns.redComponent   * 255).rounded())))
        let g = min(255, max(0, Int((ns.greenComponent * 255).rounded())))
        let b = min(255, max(0, Int((ns.blueComponent  * 255).rounded())))
        return String(format: "#%02X%02X%02X", r, g, b)
    }
}

// MARK: - Store

/// Owns and persists the 4 × 10 button bar slot grid.
///
/// Slots are encoded as JSON and stored in UserDefaults under
/// `"settings.buttonBarSlots"`. The key is also included in
/// `SyncedSettings` so the layout syncs via iCloud Drive.
@MainActor
final class ButtonBarStore: ObservableObject {

    static let shared = ButtonBarStore()
    static let numRows = ButtonBarDefaults.rowCount
    static let numCols = ButtonBarDefaults.columnCount
    private static let udKey = "settings.buttonBarSlots"

    private static let cachedDefaults: [[ButtonSlot]] = ButtonBarDefaults.slots()
    @Published var rows: [[ButtonSlot]]
    nonisolated(unsafe) private var cloudObserver: (any NSObjectProtocol)?

    private init() {
        rows = Self.cachedDefaults
        load()
        // Reload when iCloud pushes updated settings from another machine.
        cloudObserver = NotificationCenter.default.addObserver(
            forName: .dopusCloudSettingsDidChange,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in self?.load() }
        }
    }

    deinit {
        if let obs = cloudObserver {
            NotificationCenter.default.removeObserver(obs)
        }
    }

    // MARK: - Lookup

    /// Maps F1–F10 (row 0), ⇧F1–F10 (row 1), ⌥F1–F10 (row 2), and ⌃F1–F10 (row 3)
    /// to the corresponding configured button bar command.
    func userCommand(for event: NSEvent) -> UserCommand? {
        guard let (row, col) = slotCoord(for: event) else { return nil }
        return rows[row][col].userCommand
    }

    /// Returns true when the event matches a button bar slot whose configuration
    /// differs from the shipping default.
    func isCustomizedSlot(for event: NSEvent) -> Bool {
        guard let (row, col) = slotCoord(for: event) else { return false }
        let defaults = Self.cachedDefaults
        guard defaults.indices.contains(row), defaults[row].indices.contains(col) else { return false }
        let cur = rows[row][col]
        let def = defaults[row][col]
        return cur.kind != def.kind
            || cur.label != def.label
            || cur.paneCommandRaw != def.paneCommandRaw
            || cur.shellTemplate != def.shellTemplate
            || cur.openInTerminal != def.openInTerminal
            || cur.navigatePath != def.navigatePath
            || cur.colorHex != def.colorHex
    }

    private func slotCoord(for event: NSEvent) -> (row: Int, col: Int)? {
        guard let col = ButtonBarDefaults.columnIndex(forKeyCode: event.keyCode) else { return nil }
        let mods = event.modifierFlags
            .intersection(.deviceIndependentFlagsMask)
            .subtracting([.function, .numericPad, .capsLock])

        let row: Int
        if mods.isEmpty {
            row = 0
        } else if mods == .shift {
            row = 1
        } else if mods == .option {
            row = 2
        } else if mods == .control {
            row = 3
        } else {
            return nil
        }

        guard rows.indices.contains(row), rows[row].indices.contains(col) else { return nil }
        return (row, col)
    }

    // MARK: - Mutations

    func updateSlot(row: Int, col: Int, with slot: ButtonSlot) {
        guard rows.indices.contains(row), rows[row].indices.contains(col) else { return }
        rows[row][col] = slot
        Logger.operations.info(
            "button bar F\(col + 1) row \(row + 1) → \(slot.label, privacy: .public) [\(slot.kind.rawValue, privacy: .public)]"
        )
        save()
    }

    func resetRow(_ rowIdx: Int) {
        let defaults = Self.defaultSlots()
        guard defaults.indices.contains(rowIdx) else { return }
        rows[rowIdx] = defaults[rowIdx]
        Logger.operations.info("button bar row \(rowIdx + 1) reset to defaults")
        save()
    }

    func resetAll() {
        rows = Self.defaultSlots()
        Logger.operations.info("button bar fully reset to defaults")
        save()
    }

    // MARK: - Persistence

    func save() {
        guard let data = try? JSONEncoder().encode(rows) else { return }
        UserDefaults.standard.set(data, forKey: Self.udKey)
    }

    func load() {
        guard
            let data = UserDefaults.standard.data(forKey: Self.udKey),
            let loaded = try? JSONDecoder().decode([[ButtonSlot]].self, from: data)
        else { return }
        rows = normalised(loaded)
    }

    // MARK: - Defaults

    /// Default layout with file operations, navigation, selection, and common folders.
    static func defaultSlots() -> [[ButtonSlot]] {
        ButtonBarDefaults.slots()
    }

    // MARK: - Private

    /// Ensures the loaded grid is always exactly numRows × numCols,
    /// padding with empty slots if the stored data has fewer rows/cols.
    private func normalised(_ loaded: [[ButtonSlot]]) -> [[ButtonSlot]] {
        var result: [[ButtonSlot]] = (0..<Self.numRows).map { _ in
            (0..<Self.numCols).map { _ in ButtonSlot() }
        }
        for (r, row) in loaded.prefix(Self.numRows).enumerated() {
            for (c, s) in row.prefix(Self.numCols).enumerated() {
                result[r][c] = s
            }
        }
        return result
    }
}
