import DOpusCore
import AppKit

extension PaneCommand {
    /// Shipping default key binding for each command on macOS.
    /// nil means no default (user must assign one).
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
        case .viewFile:          return nil
        }
    }
}
