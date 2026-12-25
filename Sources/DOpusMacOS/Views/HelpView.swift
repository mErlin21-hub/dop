import DOpusCore
import SwiftUI

// MARK: - Section enum

private enum HelpSection: String, CaseIterable, Identifiable {
    case gettingStarted
    case shortcuts
    case navigation
    case fileOperations
    case transfers

    var id: String { rawValue }

    var title: String {
        switch self {
        case .gettingStarted:  return "Getting Started"
        case .shortcuts:       return "Keyboard Shortcuts"
        case .navigation:      return "Navigation"
        case .fileOperations:  return "File Operations"
        case .transfers:       return "Transfers & Conflicts"
        }
    }

    var icon: String {
        switch self {
        case .gettingStarted:  return "star.circle"
        case .shortcuts:       return "keyboard"
        case .navigation:      return "arrow.up.arrow.down"
        case .fileOperations:  return "doc.on.doc"
        case .transfers:       return "arrow.left.arrow.right"
        }
    }
}

// MARK: - Root view

struct HelpView: View {
    @State private var selection: HelpSection? = .gettingStarted

    var body: some View {
        HStack(spacing: 0) {
            // Sidebar
            VStack(spacing: 0) {
                List(selection: $selection) {
                    ForEach(HelpSection.allCases) { section in
                        HStack(spacing: 10) {
                            Image(systemName: section.icon)
                                .font(.system(size: 16, weight: .medium))
                                .foregroundStyle(selection == section ? Color.accentColor : Color.secondary)
                                .frame(width: 22, alignment: .center)
                            Text(section.title)
                                .font(.system(size: 14, weight: .medium))
                        }
                        .padding(.vertical, 5)
                        .tag(section)
                    }
                }
                .listStyle(.sidebar)
                Spacer()
            }
            .frame(width: 200)
            .background(Color(NSColor.windowBackgroundColor))

            Divider()

            ScrollView {
                Group {
                    switch selection ?? .gettingStarted {
                    case .gettingStarted:  GettingStartedSection()
                    case .shortcuts:       ShortcutsSection()
                    case .navigation:      NavigationSection()
                    case .fileOperations:  FileOperationsSection()
                    case .transfers:       TransfersSection()
                    }
                }
                .frame(maxWidth: .infinity, alignment: .topLeading)
                .padding(28)
            }
        }
        .frame(minWidth: 800, minHeight: 540)
        .background(Color(NSColor.controlBackgroundColor))
    }
}

// MARK: - Shared layout helpers

private struct HelpTitle: View {
    let text: String
    var body: some View {
        Text(text)
            .font(.title2.weight(.semibold))
            .padding(.bottom, 4)
    }
}

private struct HelpH2: View {
    let text: String
    var body: some View {
        Text(text)
            .font(.headline)
            .padding(.top, 16)
            .padding(.bottom, 2)
    }
}

private struct HelpBody: View {
    let text: String
    var body: some View {
        Text(text)
            .font(.body)
            .foregroundStyle(.primary)
            .fixedSize(horizontal: false, vertical: true)
    }
}

private struct HelpBullet: View {
    let text: String
    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            Text("•").foregroundStyle(.secondary)
            Text(text)
                .font(.body)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

/// A key badge — monospaced rounded pill.
private struct KeyBadge: View {
    let label: String
    var body: some View {
        Text(label)
            .font(.system(.body, design: .monospaced).weight(.medium))
            .padding(.horizontal, 7)
            .padding(.vertical, 2)
            .background(Color(NSColor.controlColor))
            .clipShape(RoundedRectangle(cornerRadius: 5))
            .overlay(
                RoundedRectangle(cornerRadius: 5)
                    .stroke(Color(NSColor.separatorColor), lineWidth: 1)
            )
    }
}

// MARK: - Getting Started

private struct GettingStartedSection: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HelpTitle(text: "Getting Started")

            HelpBody(text: "DOpus is a dual-pane file manager for macOS. Each pane shows an independent directory listing. You work in the Active pane — all operations (copy, move, rename, delete) apply there.")

            HelpH2(text: "The two panes & tabs")
            HelpBullet(text: "The active pane is highlighted with an accent border.")
            HelpBullet(text: "Press Tab to switch the active pane without using the mouse.")
            HelpBullet(text: "Single-click a row to select it. Hold ⌘ or ⇧ to extend the selection.")
            HelpBullet(text: "Use ⌘T to open a new tab, ⌘W to close the active tab, and ⌘1–9 to switch tabs.")

            HelpH2(text: "Navigating")
            HelpBullet(text: "Double-click a folder to navigate into it. Double-click a file to open it.")
            HelpBullet(text: "Press ↩ on a selected item to open it (same as double-click).")
            HelpBullet(text: "Type a path in the address bar and press ↩ to jump to any location.")
            HelpBullet(text: "Use the ← → toolbar buttons or ⌘[ / ⌘] to move through history.")

            HelpH2(text: "Transferring files")
            HelpBullet(text: "Select items in the active pane, then press F5 (copy) or F6 (move) to transfer them to the other pane.")
            HelpBullet(text: "The 4-row button bar maps to F1–F10, ⇧F1–F10, ⌥F1–F10, and ⌃F1–F10. Right-click any button to customise it.")
            HelpBullet(text: "Drag files between panes or from Finder — drops are always a copy operation.")

            HelpH2(text: "Quick tips")
            HelpBullet(text: "Press Space to toggle the native Quick Look preview panel (updates as you select files).")
            HelpBullet(text: "Press F4 (or right-click → Inspect) to open the built-in Text / Hex / Image file viewer.")
            HelpBullet(text: "Press ⌘⇧. to toggle hidden files (dotfiles).")
            HelpBullet(text: "Right-click any row for a full context menu (rename, tags, compress, duplicate, copy path, …).")
            HelpBullet(text: "Open ⌘, Settings to customise conflict policies, appearance, and keyboard shortcuts.")
        }
    }
}

// MARK: - Shortcuts (dynamic)

private struct ShortcutsSection: View {
    @ObservedObject private var store = KeyBindingsStore.shared

    private let categories = ["File Operations", "Selection", "Navigation"]

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HelpTitle(text: "Keyboard Shortcuts")

            Text("Shortcuts below reflect your current configuration. Customise them in Settings → Shortcuts (⌘,).")
                .font(.callout)
                .foregroundStyle(.secondary)
                .padding(.bottom, 4)

            let grouped = Dictionary(grouping: PaneCommand.allCases, by: \.category)

            ForEach(categories, id: \.self) { category in
                if let commands = grouped[category] {
                    HelpH2(text: category)
                    VStack(spacing: 0) {
                        ForEach(commands) { cmd in
                            HStack {
                                Text(cmd.label)
                                    .font(.body)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                Spacer()
                                if let binding = store.bindings[cmd] {
                                    KeyBadge(label: binding.displayString)
                                } else {
                                    Text("—")
                                        .foregroundStyle(.tertiary)
                                        .font(.body)
                                }
                            }
                            .padding(.vertical, 6)
                            Divider()
                        }
                    }
                }
            }

            // Hardcoded entries that live outside the store
            HelpH2(text: "Always available")
            VStack(spacing: 0) {
                ForEach([
                    ("Switch active pane", "Tab"),
                    ("New / close tab",    "⌘T / ⌘W"),
                    ("Switch tab 1–9",     "⌘1–9"),
                    ("Cancel transfer",    "Esc"),
                    ("Toggle Quick Look",  "Space  (also via Shortcuts)"),
                    ("Open Settings",      "⌘,"),
                    ("Open Help",          "⌘⇧/"),
                ], id: \.0) { label, key in
                    HStack {
                        Text(label).font(.body).frame(maxWidth: .infinity, alignment: .leading)
                        KeyBadge(label: key)
                    }
                    .padding(.vertical, 6)
                    Divider()
                }
            }

            Text("Tip: assign a binding to Selection commands (Select All, Invert, Select by Extension) in Settings → Shortcuts.")
                .font(.caption)
                .foregroundStyle(.secondary)
                .padding(.top, 12)
        }
    }
}

// MARK: - Navigation

private struct NavigationSection: View {
    @ObservedObject private var store = KeyBindingsStore.shared

    private func binding(_ cmd: PaneCommand) -> String {
        store.bindings[cmd]?.displayString ?? "—"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HelpTitle(text: "Navigation")

            HelpH2(text: "Address bar")
            HelpBullet(text: "Type any absolute or ~-relative path and press ↩ to navigate there immediately.")
            HelpBullet(text: "Press Esc to cancel editing and restore the current path.")
            HelpBullet(text: "Click the arrow button on the right side of the path bar if you prefer the mouse.")

            HelpH2(text: "Toolbar buttons")
            HelpBullet(text: "← → jump backward/forward through history for the active pane.")
            HelpBullet(text: "↑ moves to the parent directory (you can also double-click or press ↩ on the pinned '..' row).")
            HelpBullet(text: "Folder icon opens a system folder picker.")

            HelpH2(text: "Keyboard navigation")
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text("•").foregroundStyle(.secondary)
                Text("\(binding(.navigateUp))").font(.system(.body, design: .monospaced))
                Text("navigate up one level")
            }
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text("•").foregroundStyle(.secondary)
                Text("\(binding(.goBack)) / \(binding(.goForward))").font(.system(.body, design: .monospaced))
                Text("back / forward through history")
            }
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text("•").foregroundStyle(.secondary)
                Text("\(binding(.openSelected))").font(.system(.body, design: .monospaced))
                Text("open selected item")
            }
            HelpBullet(text: "↑ ↓ arrow keys (when the file list has focus) move through rows natively.")

            HelpH2(text: "Quick filter")
            HelpBullet(text: "The Quick filter box (below the toolbar) filters rows by name or kind in real time.")
            HelpBullet(text: "The row count (left of footer) updates to show filtered / total.")

            HelpH2(text: "Columns & sorting")
            HelpBullet(text: "Click any column header (Name, Kind, Size, Modified, Created, Extension, Permissions) to sort or reverse sort order.")
            HelpBullet(text: "Right-click a column header to show/hide columns, drag headers to reorder them, or manage them in Settings → Appearance.")
        }
    }
}

// MARK: - File Operations

private struct FileOperationsSection: View {
    @ObservedObject private var store = KeyBindingsStore.shared

    private func binding(_ cmd: PaneCommand) -> String {
        store.bindings[cmd]?.displayString ?? "—"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HelpTitle(text: "File Operations")

            HelpH2(text: "Rename  (\(binding(.rename)))")
            HelpBullet(text: "Select an item and press the rename key (or right-click → Rename) to rename inline.")
            HelpBullet(text: "Type the new name and press ↩ to save, or press Esc / click away to cancel.")

            HelpH2(text: "New Folder  (\(binding(.newFolder)))")
            HelpBullet(text: "Creates a new subfolder inside the current directory of the active pane.")
            HelpBullet(text: "The new folder is selected automatically after creation.")

            HelpH2(text: "Move to Trash  (\(binding(.moveToTrash)))")
            HelpBullet(text: "Moves the selected item to the system Trash.")
            HelpBullet(text: "A confirmation dialog appears if \"Confirm before Move to Trash\" is enabled in Settings → Transfers.")

            HelpH2(text: "Duplicate & Compress")
            HelpBullet(text: "Right-click → Duplicate creates a copy with \" copy\" appended to the name.")
            HelpBullet(text: "Right-click → Compress creates a .zip archive using ditto.")

            HelpH2(text: "Selection")
            HelpBullet(text: "⌘-click to toggle individual items. ⇧-click to select a range.")
            HelpBullet(text: "Assign Select All / Invert Selection / Select by Extension in Settings → Shortcuts.")
            HelpBullet(text: "Select by Extension selects all items sharing the extension of the currently selected item.")

            HelpH2(text: "Quick Look  (\(binding(.quickLook)))")
            HelpBullet(text: "Previews the selected item inline using macOS Quick Look.")
            HelpBullet(text: "Works on images, PDFs, documents, and most file types.")

            HelpH2(text: "Open in Finder")
            HelpBullet(text: "Right-click → Open in Finder reveals the item in a Finder window.")

            HelpH2(text: "Copy Path")
            HelpBullet(text: "Right-click → Copy Path puts the full POSIX path on the clipboard.")
        }
    }
}

// MARK: - Transfers & Conflicts

private struct TransfersSection: View {
    @ObservedObject private var store = KeyBindingsStore.shared

    private func binding(_ cmd: PaneCommand) -> String {
        store.bindings[cmd]?.displayString ?? "—"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HelpTitle(text: "Transfers & Conflicts")

            HelpH2(text: "Copy  (\(binding(.copyToOther)))")
            HelpBullet(text: "Copies all selected items from the active pane into the other pane's current directory.")

            HelpH2(text: "Move  (\(binding(.moveToOther)))")
            HelpBullet(text: "Moves all selected items to the other pane (source items are removed).")

            HelpH2(text: "Drag & Drop")
            HelpBullet(text: "Drag rows from either pane (or from Finder) and drop onto a pane to copy there.")
            HelpBullet(text: "Hold ⌘ while dropping to move instead of copying.")
            HelpBullet(text: "Dragging out to Finder is also supported.")

            HelpH2(text: "Conflict policies")
            HelpBody(text: "When a destination item with the same name already exists, the selected policy determines what happens:")
            HelpBullet(text: "Ask — a dialog appears before the transfer starts, letting you choose per-conflict.")
            HelpBullet(text: "Overwrite — the destination file is replaced unconditionally.")
            HelpBullet(text: "Skip — the conflicting item is left untouched; the source item is skipped.")
            HelpBullet(text: "Rename — the incoming file is renamed with a numeric suffix, e.g. file (1).txt.")

            HelpH2(text: "Changing the default policy")
            HelpBullet(text: "Set a permanent default conflict policy in Settings → Transfers.")

            HelpH2(text: "Progress & cancellation")
            HelpBullet(text: "A progress bar appears at the bottom during any transfer.")
            HelpBullet(text: "Press Escape to cancel an in-progress transfer.")

            HelpH2(text: "Same-path guard")
            HelpBullet(text: "Copying or moving when both panes show the same directory is blocked to prevent accidental overwrites.")
        }
    }
}
