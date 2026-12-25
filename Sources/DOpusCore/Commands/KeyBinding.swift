import Foundation

/// A serialisable keyboard shortcut: physical key code + raw modifier mask.
/// Platform-specific conveniences (NSEvent init, matches, displayString) live in
/// KeyBinding+macOS.swift inside DOpusMacOS.
package struct KeyBinding: Codable, Hashable, Sendable {
    package let keyCode: UInt16
    /// Raw modifier bitmask (NSEvent.ModifierFlags.rawValue on macOS).
    package let modifiers: UInt

    package init(keyCode: UInt16, modifiers: UInt = 0) {
        self.keyCode   = keyCode
        self.modifiers = modifiers
    }

    package static func keyName(for keyCode: UInt16) -> String {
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
        // Navigation keys
        case 115: return "Home"; case 119: return "End"
        case 116: return "PgUp"; case 121: return "PgDn"
        // Digits
        case 29:  return "0";  case 18:  return "1";  case 19:  return "2";  case 20:  return "3"
        case 21:  return "4";  case 23:  return "5";  case 22:  return "6";  case 26:  return "7"
        case 28:  return "8";  case 25:  return "9"
        // Punctuation (US QWERTY key codes)
        case 27:  return "-";  case 24:  return "=";  case 42:  return "\\"; case 41:  return ";"
        case 39:  return "'";  case 43:  return ",";  case 47:  return ".";  case 44:  return "/"
        case 50:  return "`"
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
