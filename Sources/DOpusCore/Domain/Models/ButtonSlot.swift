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
