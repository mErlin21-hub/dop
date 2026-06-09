import Foundation

/// Persistent data model for one button bar slot.
/// Pure data — no AppKit/UIKit dependency. Lives in Core so SettingsSyncService can encode/decode it.
struct ButtonSlot: Codable, Identifiable, Sendable {

    enum SlotKind: String, Codable, Sendable {
        case none, pane, shell, navigate
    }

    var id: UUID = UUID()
    var label: String = ""
    var kind: SlotKind = .none
    /// `PaneCommand.rawValue` — populated when `kind == .pane`.
    var paneCommandRaw: String = ""
    /// Shell template string — populated when `kind == .shell`.
    var shellTemplate: String = ""
    /// Optional CSS-style "#RRGGBB" tint for the button face.
    var colorHex: String? = nil
    /// When `true` and `kind == .shell`, the command is run in a new Terminal window
    /// instead of silently in the background.
    var openInTerminal: Bool = false
    /// Target path — populated when `kind == .navigate`.
    var navigatePath: String = ""

    /// The `UserCommand` this slot triggers, or `nil` when the slot is empty.
    var userCommand: UserCommand? {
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

    var hasAction: Bool { userCommand != nil }
}
