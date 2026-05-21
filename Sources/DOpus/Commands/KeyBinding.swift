import AppKit

/// A serialisable keyboard shortcut: physical key code + modifier mask.
struct KeyBinding: Codable, Hashable {
    let keyCode: UInt16
    let modifiers: UInt   // NSEvent.ModifierFlags & .deviceIndependentFlagsMask

    init(keyCode: UInt16, modifiers: UInt = 0) {
        self.keyCode  = keyCode
        self.modifiers = NSEvent.ModifierFlags(rawValue: modifiers)
            .intersection(.deviceIndependentFlagsMask).rawValue
    }

    /// Convenience init from a live key-down event (always succeeds).
    init(event: NSEvent) {
        keyCode   = event.keyCode
        modifiers = event.modifierFlags.intersection(.deviceIndependentFlagsMask).rawValue
    }

    func matches(_ event: NSEvent) -> Bool {
        event.keyCode == keyCode
            && event.modifierFlags.intersection(.deviceIndependentFlagsMask).rawValue == modifiers
    }

    /// Human-readable string, e.g. "⌘⇧F5" or "⌫".
    var displayString: String {
        let flags = NSEvent.ModifierFlags(rawValue: modifiers)
        var parts = [String]()
        if flags.contains(.control) { parts.append("⌃") }
        if flags.contains(.option)  { parts.append("⌥") }
        if flags.contains(.shift)   { parts.append("⇧") }
        if flags.contains(.command) { parts.append("⌘") }
        parts.append(Self.keyName(for: keyCode))
        return parts.joined()
    }

    static func keyName(for keyCode: UInt16) -> String {
        switch keyCode {
        // Function keys
        case 122: return "F1";  case 120: return "F2";  case 99:  return "F3"
        case 118: return "F4";  case 96:  return "F5";  case 97:  return "F6"
        case 98:  return "F7";  case 100: return "F8";  case 101: return "F9"
        case 109: return "F10"; case 103: return "F11"; case 111: return "F12"
        // Special keys
        case 36:  return "↩";   case 48:  return "⇥";   case 49:  return "Space"
        case 51:  return "⌫";   case 117: return "⌦";   case 53:  return "Esc"
        // Arrow keys
        case 123: return "←";   case 124: return "→";   case 125: return "↓";   case 126: return "↑"
        // Brackets (for Finder-style ⌘[ / ⌘])
        case 33:  return "[";   case 30:  return "]"
        // Letters (US QWERTY key codes)
        case 0:   return "A";  case 11:  return "B";  case 8:   return "C";  case 2:   return "D"
        case 14:  return "E";  case 3:   return "F";  case 5:   return "G";  case 4:   return "H"
        case 34:  return "I";  case 38:  return "J";  case 40:  return "K";  case 37:  return "L"
        case 46:  return "M";  case 45:  return "N";  case 31:  return "O";  case 35:  return "P"
        case 12:  return "Q";  case 15:  return "R";  case 1:   return "S";  case 17:  return "T"
        case 32:  return "U";  case 9:   return "V";  case 13:  return "W";  case 7:   return "X"
        case 16:  return "Y";  case 6:   return "Z"
        default: return "[\(keyCode)]"
        }
    }
}
