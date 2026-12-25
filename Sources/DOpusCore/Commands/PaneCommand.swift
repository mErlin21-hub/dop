import Foundation

/// Every user-invocable action that can be bound to a key.
/// ContentView dispatches pane-level commands to PaneViewModel.dispatch(_:);
/// app-level commands (copy/move/newFolder/rename/trash) are handled in ContentView.
package enum PaneCommand: String, CaseIterable, Identifiable, Codable {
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
    case viewFile

    package var id: String { rawValue }

    package var label: String {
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
        case .viewFile:          return "Inspect File"
        }
    }

    package var category: String {
        switch self {
        case .rename, .copyToOther, .moveToOther, .newFolder, .moveToTrash:
            return "File Operations"
        case .selectAll, .invertSelection, .selectByExtension:
            return "Selection"
        case .navigateUp, .goBack, .goForward, .openSelected, .quickLook, .viewFile:
            return "Navigation"
        }
    }

}
