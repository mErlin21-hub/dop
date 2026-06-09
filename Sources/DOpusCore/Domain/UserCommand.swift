import Foundation

/// Extended command type for the button bar and future custom commands.
/// Key bindings remain PaneCommand; UserCommand is used where a slot can be
/// an internal pane command OR a shell invocation with {f}/{s}/{d} expansion.
package enum UserCommand: Sendable {
    case pane(PaneCommand)
    case shell(template: String, label: String, openInTerminal: Bool)
    case navigate(path: String)

    package var displayLabel: String {
        switch self {
        case .pane(let cmd):           return cmd.label
        case .shell(_, let label, _): return label.isEmpty ? "Shell" : label
        case .navigate(let path):     return (path as NSString).lastPathComponent
        }
    }
}
