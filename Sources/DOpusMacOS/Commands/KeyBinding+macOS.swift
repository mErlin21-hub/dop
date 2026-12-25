import DOpusCore
import AppKit

extension KeyBinding {
    /// Create a binding from a live key-down NSEvent.
    /// Strips .function and .numericPad so bare F-keys and arrow keys
    /// record with 0 modifiers and match consistently.
    init(event: NSEvent) {
        let stripped: NSEvent.ModifierFlags = [.function, .numericPad, .capsLock]
        let mods = event.modifierFlags
            .intersection(.deviceIndependentFlagsMask)
            .subtracting(stripped)
            .rawValue
        self.init(keyCode: event.keyCode, modifiers: mods)
    }

    /// Returns true when the binding matches the given key-down event.
    func matches(_ event: NSEvent) -> Bool {
        let stripped: NSEvent.ModifierFlags = [.function, .numericPad, .capsLock]
        let eventMods = event.modifierFlags
            .intersection(.deviceIndependentFlagsMask)
            .subtracting(stripped)
        let storedMods = NSEvent.ModifierFlags(rawValue: modifiers)
            .intersection(.deviceIndependentFlagsMask)
            .subtracting(stripped)
        return event.keyCode == keyCode && eventMods == storedMods
    }

    /// Human-readable string, e.g. "⌘⇧F5" or "⌫".
    var displayString: String {
        let flags = NSEvent.ModifierFlags(rawValue: modifiers)
        var parts = [String]()
        if flags.contains(.control) { parts.append("⌃") }
        if flags.contains(.option)  { parts.append("⌥") }
        if flags.contains(.shift)   { parts.append("⇧") }
        if flags.contains(.command) { parts.append("⌘") }
        parts.append(KeyBinding.keyName(for: keyCode))
        return parts.joined()
    }
}
