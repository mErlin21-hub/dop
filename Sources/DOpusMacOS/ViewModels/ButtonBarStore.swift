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
        guard str.count == 6 || str.count == 8 else { return nil }
        var value: UInt64 = 0
        guard Scanner(string: str).scanHexInt64(&value) else { return nil }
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
        let r = Int((ns.redComponent   * 255).rounded())
        let g = Int((ns.greenComponent * 255).rounded())
        let b = Int((ns.blueComponent  * 255).rounded())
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

    @Published var rows: [[ButtonSlot]]

    private init() {
        rows = Self.defaultSlots()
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
