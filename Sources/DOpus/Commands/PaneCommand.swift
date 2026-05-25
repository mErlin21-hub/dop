import AppKit

/// Every user-invocable action that can be bound to a key.
/// ContentView dispatches pane-level commands to PaneViewModel.dispatch(_:);
/// app-level commands (copy/move/newFolder/rename/trash) are handled in ContentView.
enum PaneCommand: String, CaseIterable, Identifiable, Codable {
    // File operations (handled by ContentView — need UI dialogs or dual-pane context)
    case rename
    case copyToOther
    case moveToOther
    case newFolder
    case moveToTrash
    // Selection (dispatched to PaneViewModel)
    case selectAll
    case invertSelection
    case selectByExtension
    // Navigation (dispatched to PaneViewModel)
    case navigateUp
    case goBack
    case goForward
    case openSelected
    case quickLook

    var id: String { rawValue }

    var label: String {
        switch self {
        case .rename:            return "Rename"
        case .copyToOther:       return "Copy to Other Pane"
        case .moveToOther:       return "Move to Other Pane"
        case .newFolder:         return "New Folder"
        case .moveToTrash:       return "Move to Trash"
        case .selectAll:         return "Select All"
        case .invertSelection:   return "Invert Selection"
        case .selectByExtension: return "Select by Extension"
        case .navigateUp:        return "Navigate Up"
        case .goBack:            return "Go Back"
        case .goForward:         return "Go Forward"
        case .openSelected:      return "Open Selected"
        case .quickLook:         return "Quick Look"
        }
    }

    var category: String {
        switch self {
        case .rename, .copyToOther, .moveToOther, .newFolder, .moveToTrash:
            return "File Operations"
        case .selectAll, .invertSelection, .selectByExtension:
            return "Selection"
        case .navigateUp, .goBack, .goForward, .openSelected, .quickLook:
            return "Navigation"
        }
    }

    /// Shipping defaults — nil means no binding (user must assign one).
    var defaultBinding: KeyBinding? {
        let cmd = NSEvent.ModifierFlags.command.rawValue
        switch self {
        case .rename:            return KeyBinding(keyCode: 120)               // F2
        case .copyToOther:       return KeyBinding(keyCode: 96)                // F5
        case .moveToOther:       return KeyBinding(keyCode: 97)                // F6
        case .newFolder:         return KeyBinding(keyCode: 98)                // F7
        case .moveToTrash:       return KeyBinding(keyCode: 51)                // ⌫
        case .selectAll:         return nil                                     // use native Table ⌘A
        case .invertSelection:   return nil
        case .selectByExtension: return nil
        case .navigateUp:        return KeyBinding(keyCode: 126, modifiers: cmd) // ⌘↑
        case .goBack:            return KeyBinding(keyCode: 33,  modifiers: cmd) // ⌘[
        case .goForward:         return KeyBinding(keyCode: 30,  modifiers: cmd) // ⌘]
        case .openSelected:      return KeyBinding(keyCode: 36)                // ↩
        case .quickLook:         return KeyBinding(keyCode: 49)                // Space
        }
    }
}
