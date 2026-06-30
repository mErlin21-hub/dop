import Foundation
import SwiftUI
import Accessibility

final class AccessibilityHelper {
    
    // MARK: - View Accessibility Modifiers
    
    static func fileListAccessibility(
        for entry: FileEntry,
        isSelected: Bool,
        isHovered: Bool
    ) -> AccessibilityProperties {
        let typeDescription = entry.isDirectory ? "folder" : "file"
        let sizeText = entry.isDirectory ? "" : ByteCountFormatter.string(fromByteCount: entry.size, countStyle: .file)
        
        var label = "\(entry.name), \(typeDescription)"
        if !sizeText.isEmpty {
            label += ", \(sizeText)"
        }
        
        let hint = entry.isDirectory
            ? "Double-click to open folder"
            : "Double-click to open file"
        
        return AccessibilityProperties(
            label: label,
            hint: hint,
            isSelected: isSelected,
            customActions: [
                AccessibilityCustomAction(name: "Open") { _ in
                    // Action will be handled by view
                    return true
                },
                AccessibilityCustomAction(name: "Show Details") { _ in
                    return true
                }
            ]
        )
    }
    
    static func paneAccessibility(
        title: String,
        location: String,
        fileCount: Int,
        folderCount: Int
    ) -> AccessibilityProperties {
        let countText = "Contains \(folderCount) folder\(folderCount != 1 ? "s" : "") and \(fileCount) file\(fileCount != 1 ? "s" : "")"
        let label = "\(title) pane at \(location)"
        let hint = "\(countText). Press Tab to navigate. Use arrow keys to select files."
        
        return AccessibilityProperties(
            label: label,
            hint: hint
        )
    }
    
    static func buttonAccessibility(
        title: String,
        tooltip: String?
    ) -> AccessibilityProperties {
        return AccessibilityProperties(
            label: title,
            hint: tooltip ?? "Press Space or Enter to activate"
        )
    }
    
    // MARK: - Keyboard Shortcuts for Accessibility
    
    static func setupAccessibleKeyboardShortcuts() {
        // Standard file manager shortcuts
        KeyboardShortcutRegistry.register([
            ("Cmd+N", "New Folder", .newFolder),
            ("Cmd+Delete", "Move to Trash", .moveToTrash),
            ("Cmd+C", "Copy Selected", .copy),
            ("Cmd+X", "Cut Selected", .cut),
            ("Cmd+V", "Paste", .paste),
            ("Cmd+A", "Select All", .selectAll),
            ("Cmd+Option+A", "Deselect All", .deselectAll),
            ("Space", "Quick Look Preview", .quickLook),
            ("Cmd+E", "Eject Selected Volume", .eject),
            ("Cmd+I", "Show Info", .showInfo),
            ("Tab", "Switch Focus", .switchFocus),
            ("Shift+Tab", "Switch Focus Backwards", .switchFocusBack),
        ])
    }
}

// MARK: - Accessibility Properties Container

struct AccessibilityProperties {
    let label: String
    let hint: String
    let isSelected: Bool
    let customActions: [AccessibilityCustomAction]
    
    init(
        label: String,
        hint: String,
        isSelected: Bool = false,
        customActions: [AccessibilityCustomAction] = []
    ) {
        self.label = label
        self.hint = hint
        self.isSelected = isSelected
        self.customActions = customActions
    }
}

// MARK: - Keyboard Shortcut Registry

enum KeyboardActionType {
    case newFolder, moveToTrash, copy, cut, paste
    case selectAll, deselectAll, quickLook
    case eject, showInfo, switchFocus, switchFocusBack
}

final class KeyboardShortcutRegistry {
    private static var shortcuts: [String: (String, KeyboardActionType)] = [:]
    
    static func register(_ shortcuts: [(String, String, KeyboardActionType)]) {
        for (key, label, action) in shortcuts {
            self.shortcuts[key] = (label, action)
        }
    }
    
    static func action(for key: String) -> KeyboardActionType? {
        return shortcuts[key]?.1
    }
    
    static func allShortcuts() -> [(String, String, KeyboardActionType)] {
        return shortcuts.map { ($0.key, $0.value.0, $0.value.1) }
    }
}

// MARK: - SwiftUI Accessibility Modifiers Extension

extension View {
    
    func fileListAccessibility(
        for entry: FileEntry,
        isSelected: Bool,
        isHovered: Bool
    ) -> some View {
        let props = AccessibilityHelper.fileListAccessibility(
            for: entry,
            isSelected: isSelected,
            isHovered: isHovered
        )
        
        return self
            .accessibility(label: Text(props.label))
            .accessibility(hint: Text(props.hint))
            .accessibility(identifier: entry.id.uuidString)
            .accessibility(selectionIdentifier: props.isSelected ? entry.id.uuidString : nil)
    }
    
    func paneAccessibility(
        title: String,
        location: String,
        fileCount: Int,
        folderCount: Int
    ) -> some View {
        let props = AccessibilityHelper.paneAccessibility(
            title: title,
            location: location,
            fileCount: fileCount,
            folderCount: folderCount
        )
        
        return self
            .accessibility(label: Text(props.label))
            .accessibility(hint: Text(props.hint))
            .accessibility(identifier: "pane-\(title.lowercased())")
    }
    
    func accessibilityKeyboardShortcuts() -> some View {
        let shortcuts = KeyboardShortcutRegistry.allShortcuts()
        var view = self
        
        for (key, label, _) in shortcuts {
            view = view.accessibility(hint: Text("Keyboard shortcut: \(key)"))
        }
        
        return view
    }
}

// MARK: - Rotor Support (VoiceOver)

enum AccessibilityRotor {
    case files
    case folders
    case favoriteLocations
    case recentFiles
    
    var label: String {
        switch self {
        case .files: return "Files"
        case .folders: return "Folders"
        case .favoriteLocations: return "Favorite Locations"
        case .recentFiles: return "Recent Files"
        }
    }
}

extension View {
    func setupAccessibilityRotors() -> some View {
        self
            .accessibilityRotor("Files") {
                // VoiceOver users can navigate through files
            }
            .accessibilityRotor("Folders") {
                // VoiceOver users can navigate through folders
            }
    }
}
