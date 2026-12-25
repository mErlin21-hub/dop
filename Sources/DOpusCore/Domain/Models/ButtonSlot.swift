import Foundation

/// Persistent data model for one button bar slot.
/// Pure data — no AppKit/UIKit dependency. Lives in Core so SettingsSyncService can encode/decode it.
package struct ButtonSlot: Codable, Identifiable, Sendable {

    package enum SlotKind: String, Codable, Sendable {
        case none, pane, shell, navigate
    }

    package var id: UUID = UUID()
    package var label: String = ""
    package var kind: SlotKind = .none
    /// `PaneCommand.rawValue` — populated when `kind == .pane`.
    package var paneCommandRaw: String = ""
    /// Shell template string — populated when `kind == .shell`.
    package var shellTemplate: String = ""
    /// Optional CSS-style "#RRGGBB" tint for the button face.
    package var colorHex: String? = nil
    /// When `true` and `kind == .shell`, the command is run in a new Terminal window
    /// instead of silently in the background.
    package var openInTerminal: Bool = false
    /// Target path — populated when `kind == .navigate`.
    package var navigatePath: String = ""

    /// The `UserCommand` this slot triggers, or `nil` when the slot is empty.
    package var userCommand: UserCommand? {
        switch kind {
        case .none:
            return nil
        case .pane:
            guard let cmd = PaneCommand(rawValue: paneCommandRaw) else { return nil }
            return .pane(cmd)
        case .shell:
            let tpl = shellTemplate.trimmingCharacters(in: .whitespaces)
            guard !tpl.isEmpty else { return nil }
            return .shell(template: tpl, label: label, openInTerminal: openInTerminal)
        case .navigate:
            let p = navigatePath.trimmingCharacters(in: .whitespaces)
            guard !p.isEmpty else { return nil }
            return .navigate(path: (p as NSString).expandingTildeInPath)
        }
    }

    package var hasAction: Bool { userCommand != nil }

    /// Empty slot.
    package init() {}

    /// Convenience init used by ButtonBarStore defaults.
    package init(label: String, kind: SlotKind, paneCommandRaw: String = "",
                 shellTemplate: String = "", colorHex: String? = nil,
                 openInTerminal: Bool = false, navigatePath: String = "") {
        self.label = label
        self.kind = kind
        self.paneCommandRaw = paneCommandRaw
        self.shellTemplate = shellTemplate
        self.colorHex = colorHex
        self.openInTerminal = openInTerminal
        self.navigatePath = navigatePath
    }
}

package enum ButtonBarDefaults {
    package static let rowCount = 4
    package static let columnCount = 10

    /// macOS physical key codes for F1 through F10 in column order (0...9).
    package static let functionKeyCodes: [UInt16] = [122, 120, 99, 118, 96, 97, 98, 100, 101, 109]

    /// Maps a physical key code (F1–F10) to a 0-based button bar column index, or nil.
    package static func columnIndex(forKeyCode keyCode: UInt16) -> Int? {
        functionKeyCodes.firstIndex(of: keyCode)
    }

    package static func slots() -> [[ButtonSlot]] {
        var grid = (0..<rowCount).map { _ in
            (0..<columnCount).map { _ in ButtonSlot() }
        }

        func pane(_ label: String, _ command: PaneCommand, color: String) -> ButtonSlot {
            ButtonSlot(label: label, kind: .pane, paneCommandRaw: command.rawValue, colorHex: color)
        }

        func navigate(_ label: String, _ path: String) -> ButtonSlot {
            ButtonSlot(label: label, kind: .navigate, colorHex: "#CA8A04", navigatePath: path)
        }

        func shell(_ label: String, _ template: String, openInTerminal: Bool = false) -> ButtonSlot {
            ButtonSlot(
                label: label,
                kind: .shell,
                shellTemplate: template,
                colorHex: "#0F766E",
                openInTerminal: openInTerminal
            )
        }

        grid[0][1] = pane("Rename", .rename, color: "#2563EB")
        grid[0][2] = pane("View", .quickLook, color: "#0891B2")
        grid[0][3] = pane("Inspect", .viewFile, color: "#0284C7")
        grid[0][4] = pane("Copy", .copyToOther, color: "#16A34A")
        grid[0][5] = pane("Move", .moveToOther, color: "#D97706")
        grid[0][6] = pane("New Dir", .newFolder, color: "#0F766E")
        grid[0][7] = pane("Delete", .moveToTrash, color: "#DC2626")

        grid[1][0] = pane("Up", .navigateUp, color: "#2563EB")
        grid[1][1] = pane("Back", .goBack, color: "#2563EB")
        grid[1][2] = pane("Forward", .goForward, color: "#2563EB")
        grid[1][3] = pane("Open", .openSelected, color: "#0891B2")
        grid[1][4] = pane("Select All", .selectAll, color: "#7C3AED")
        grid[1][5] = pane("Invert", .invertSelection, color: "#7C3AED")
        grid[1][6] = pane("Same Ext", .selectByExtension, color: "#7C3AED")

        grid[2][0] = navigate("Home", "~")
        grid[2][1] = navigate("Desktop", "~/Desktop")
        grid[2][2] = navigate("Documents", "~/Documents")
        grid[2][3] = navigate("Downloads", "~/Downloads")

        grid[3][0] = shell("Terminal", "cd \"{s}\"", openInTerminal: true)
        grid[3][1] = shell("List Files", "ls -la \"{s}\"")
        grid[3][2] = shell("Disk Usage", "du -sh \"{s}\"")
        grid[3][3] = shell("Git Status", "git -C \"{s}\" status --short --branch")
        grid[3][4] = shell("File Info", "if [ -n \"{p}\" ]; then file \"{p}\"; else echo 'Select a file first'; fi")
        grid[3][5] = shell("SHA-256", "if [ -n \"{p}\" ]; then shasum -a 256 \"{p}\"; else echo 'Select a file first'; fi")

        return grid
    }
}
