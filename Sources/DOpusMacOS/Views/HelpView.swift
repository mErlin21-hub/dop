import AppKit
import DOpusCore
import SwiftUI

// MARK: - Section enum

private enum HelpSection: String, CaseIterable, Identifiable {
    case gettingStarted
    case shortcuts
    case navigationColumns
    case fileOperations
    case transfersQueue
    case powerTools
    case archivesSearchNetwork
    case buttonBarTokens
    case automationCLI
    case settingsSync

    var id: String { rawValue }

    var title: String {
        switch self {
        case .gettingStarted:        return "Getting Started"
        case .shortcuts:             return "Keyboard Shortcuts"
        case .navigationColumns:     return "Navigation & Columns"
        case .fileOperations:        return "File Operations & Preview"
        case .transfersQueue:        return "Transfers & Queue"
        case .powerTools:            return "Batch Rename, Compare & Info"
        case .archivesSearchNetwork: return "Archives, Search & Network"
        case .buttonBarTokens:       return "Button Bar & Shell Tokens"
        case .automationCLI:         return "Automation, CLI & AI (MCP)"
        case .settingsSync:          return "Settings, File Types & Sync"
        }
    }

    var icon: String {
        switch self {
        case .gettingStarted:        return "star.circle"
        case .shortcuts:             return "keyboard"
        case .navigationColumns:     return "arrow.up.arrow.down"
        case .fileOperations:        return "doc.on.doc"
        case .transfersQueue:        return "arrow.left.arrow.right"
        case .powerTools:            return "wand.and.stars"
        case .archivesSearchNetwork: return "archivebox"
        case .buttonBarTokens:       return "rectangle.grid.3x2"
        case .automationCLI:         return "terminal"
        case .settingsSync:          return "gearshape"
        }
    }

    /// Extra searchable terms so the sidebar search matches features, shortcuts, tokens, CLI, and MCP tools.
    var keywords: [String] {
        switch self {
        case .gettingStarted:
            return ["dual pane", "active pane", "tab", "favorites", "drive strip", "status footer", "overview", "welcome"]
        case .shortcuts:
            return ["hotkey", "keybinding", "bindings", "f1", "f2", "f3", "f4", "f5", "f6", "f7", "f8", "f9", "f10", "cmd", "esc", "space", "record", "reset"]
        case .navigationColumns:
            return ["address bar", "path", "autocomplete", "parent", "..", "history", "back", "forward", "up", "tabs", "favorites", "sidebar", "quick filter", "sort", "columns", "created", "extension", "permissions", "tags", "drag handle", "hidden", "dotfiles", "git", "icons", "thumbnails", "sf symbols"]
        case .fileOperations:
            return ["rename", "inline", "new folder", "trash", "delete permanently", "duplicate", "compress", "zip", "selection", "select all", "invert", "finder tags", "red", "orange", "yellow", "green", "blue", "purple", "gray", "quick look", "file viewer", "text", "hex", "image", "folder size", "open in finder", "copy path"]
        case .transfersQueue:
            return ["copy", "move", "streaming", "progress", "atomic", "symlink", "cross-volume", "drag", "drop", "command drop", "conflict", "ask", "overwrite", "skip", "rename", "same path", "operations queue", "drawer", "cancel", "esc"]
        case .powerTools:
            return ["batch rename", "multi-rename", "[N]", "[E]", "[C]", "[P]", "regex", "find", "replace", "case", "counter", "cyclic swap", "undo", "compare", "sync", "left only", "right only", "newer", "different", "identical", "sha-256", "get info", "inspector", "chmod", "xattr", "extended attributes", "md5", "checksum", "hash", "verify"]
        case .archivesSearchNetwork:
            return ["zip", "tar", "tgz", "gz", "bz2", "xz", "7z", "extract", "browse archive", "zip slip", "spotlight", "mdquery", "content search", "regex", "network", "smb", "afp", "webdav", "bonjour", "netfs", "mount", "eject", "recent servers"]
        case .buttonBarTokens:
            return ["button bar", "slots", "f1", "f10", "shift", "option", "control", "color", "terminal", "chaining", "multi-line", "parameter", "token", "{f}", "{F}", "{p}", "{P}", "{s}", "{d}", "{n}", "{e}", "{b}", "{~}", "{v:", "{r}", "{r:", "{{", "}}"]
        case .automationCLI:
            return ["cli", "dopus-cli", "dopus", "install-cli", "open", "context", "inspect", "compare", "search", "archive", "rename-preview", "quicklook", "mcp", "model context protocol", "ai", "agent", "socket", "dopus.sock", "dopus_get_context", "dopus_navigate", "dopus_compare", "dopus_search", "dopus_inspect", "dopus_archive", "dopus_batch_rename_preview", "dopus_transfer", "dopus_quicklook", "shortcuts", "siri", "app intents", "applescript", "jxa", "sdef", "osascript"]
        case .settingsSync:
            return ["preferences", "general", "appearance", "transfers", "shortcuts", "file types", "scripting", "matcher", "glob", "bundle id", "variables", "menu bar", "icloud", "sync", "dopus-settings.json", "logs", "os.logger", "diagnostics"]
        }
    }

    func matches(_ query: String) -> Bool {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !q.isEmpty else { return true }
        if title.lowercased().contains(q) { return true }
        return keywords.contains { $0.lowercased().contains(q) }
    }
}

// MARK: - Root view

struct HelpView: View {
    @State private var selection: HelpSection? = .gettingStarted
    @State private var searchText: String = ""

    private var filteredSections: [HelpSection] {
        HelpSection.allCases.filter { $0.matches(searchText) }
    }

    var body: some View {
        HStack(spacing: 0) {
            // Sidebar
            VStack(spacing: 0) {
                HStack(spacing: 6) {
                    Image(systemName: "magnifyingglass")
                        .font(.system(size: 11.5))
                        .foregroundStyle(.secondary)
                    TextField("Search help…", text: $searchText)
                        .textFieldStyle(.plain)
                        .font(.system(size: 12))
                        .accessibilityIdentifier("help.searchField")
                    if !searchText.isEmpty {
                        Button {
                            searchText = ""
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                                .font(.system(size: 11))
                                .foregroundStyle(.tertiary)
                        }
                        .buttonStyle(.plain)
                        .help("Clear search")
                    }
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 6)
                .background(
                    RoundedRectangle(cornerRadius: 6)
                        .fill(Color.primary.opacity(0.05))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 6)
                        .stroke(Color.primary.opacity(0.10), lineWidth: 0.75)
                )
                .padding(10)

                if filteredSections.isEmpty {
                    VStack(spacing: 6) {
                        Image(systemName: "questionmark.circle")
                            .font(.title3)
                            .foregroundStyle(.tertiary)
                        Text("No matching help topics")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    List(selection: $selection) {
                        ForEach(filteredSections) { section in
                            HStack(spacing: 9) {
                                Image(systemName: section.icon)
                                    .font(.system(size: 14, weight: .medium))
                                    .foregroundStyle(selection == section ? Color.accentColor : Color.secondary)
                                    .frame(width: 20, alignment: .center)
                                Text(section.title)
                                    .font(.system(size: 13, weight: .medium))
                                    .lineLimit(2)
                            }
                            .padding(.vertical, 4)
                            .tag(section)
                        }
                    }
                    .listStyle(.sidebar)
                    .accessibilityIdentifier("help.sidebar")
                }

                Divider()
                HStack {
                    Text("DOpus \(AppVersion.version)")
                        .font(.caption)
                        .foregroundStyle(.tertiary)
                        .accessibilityIdentifier("help.version")
                    Spacer()
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
            }
            .frame(width: 230)
            .background(Color(NSColor.windowBackgroundColor))

            Divider()

            ScrollView {
                Group {
                    if let active = selection, filteredSections.contains(active) {
                        sectionContent(for: active)
                    } else if let first = filteredSections.first {
                        sectionContent(for: first)
                    } else {
                        VStack(spacing: 8) {
                            Image(systemName: "magnifyingglass")
                                .font(.largeTitle)
                                .foregroundStyle(.tertiary)
                            Text("No matching help topics")
                                .font(.headline)
                            Text("Try searching for a shortcut, feature name, shell token, CLI command, or MCP tool.")
                                .font(.callout)
                                .foregroundStyle(.secondary)
                                .multilineTextAlignment(.center)
                        }
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .padding(.top, 80)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .topLeading)
                .padding(28)
            }
        }
        .frame(minWidth: 860, minHeight: 560)
        .background(Color(NSColor.controlBackgroundColor))
        .onChange(of: searchText) { _, _ in
            if let current = selection, filteredSections.contains(current) {
                return
            }
            selection = filteredSections.first
        }
    }

    @ViewBuilder
    private func sectionContent(for section: HelpSection) -> some View {
        switch section {
        case .gettingStarted:        GettingStartedSection()
        case .shortcuts:             ShortcutsSection()
        case .navigationColumns:     NavigationColumnsSection()
        case .fileOperations:        FileOperationsSection()
        case .transfersQueue:        TransfersQueueSection()
        case .powerTools:            PowerToolsSection()
        case .archivesSearchNetwork: ArchivesSearchNetworkSection()
        case .buttonBarTokens:       ButtonBarTokensSection()
        case .automationCLI:         AutomationCLISection()
        case .settingsSync:          SettingsSyncSection()
        }
    }
}

// MARK: - Shared layout helpers

private struct HelpTitle: View {
    let text: String
    var body: some View {
        Text(text)
            .font(.title2.weight(.semibold))
            .padding(.bottom, 2)
    }
}

private struct HelpSubtitle: View {
    let text: String
    var body: some View {
        Text(text)
            .font(.callout)
            .foregroundStyle(.secondary)
            .padding(.bottom, 6)
            .fixedSize(horizontal: false, vertical: true)
    }
}

private struct HelpH2: View {
    let text: String
    var body: some View {
        Text(text)
            .font(.headline)
            .padding(.top, 14)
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
        HStack(alignment: .firstTextBaseline, spacing: 7) {
            Text("•").foregroundStyle(.secondary)
            Text(text)
                .font(.body)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

private struct KeyBadge: View {
    let label: String
    var body: some View {
        Text(label)
            .font(.system(.callout, design: .monospaced).weight(.medium))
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

private struct HelpKeyRow: View {
    let label: String
    let key: String
    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                Text(label)
                    .font(.body)
                    .frame(maxWidth: .infinity, alignment: .leading)
                KeyBadge(label: key)
            }
            .padding(.vertical, 6)
            Divider()
        }
    }
}

private struct HelpTokenRow: View {
    let code: String
    let description: String
    var body: some View {
        VStack(spacing: 0) {
            HStack(alignment: .firstTextBaseline, spacing: 12) {
                Text(code)
                    .font(.system(.callout, design: .monospaced).weight(.medium))
                    .foregroundStyle(Color.accentColor)
                    .frame(minWidth: 145, alignment: .leading)
                    .textSelection(.enabled)
                Text(description)
                    .font(.body)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.vertical, 5)
            Divider()
        }
    }
}

private struct HelpCodeBlock: View {
    let code: String
    @State private var copied = false

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Text(code)
                .font(.system(size: 11.5, design: .monospaced))
                .foregroundStyle(.primary)
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.vertical, 2)

            Button {
                let pb = NSPasteboard.general
                pb.clearContents()
                pb.setString(code, forType: .string)
                copied = true
                Task { @MainActor in
                    try? await Task.sleep(for: .seconds(1.5))
                    copied = false
                }
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: copied ? "checkmark" : "doc.on.doc")
                        .font(.system(size: 10.5))
                    Text(copied ? "Copied" : "Copy")
                        .font(.caption)
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .background(Color(NSColor.controlColor))
                .clipShape(RoundedRectangle(cornerRadius: 5))
                .overlay(
                    RoundedRectangle(cornerRadius: 5)
                        .stroke(Color(NSColor.separatorColor), lineWidth: 0.75)
                )
            }
            .buttonStyle(.plain)
            .help("Copy snippet to clipboard")
        }
        .padding(10)
        .background(Color.primary.opacity(0.04))
        .clipShape(RoundedRectangle(cornerRadius: 8))
        .overlay(
            RoundedRectangle(cornerRadius: 8)
                .stroke(Color.primary.opacity(0.10), lineWidth: 0.75)
        )
    }
}

private struct HelpCallout: View {
    let icon: String
    let tint: Color
    let text: String

    var body: some View {
        HStack(alignment: .top, spacing: 9) {
            Image(systemName: icon)
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(tint)
                .padding(.top, 1)
            Text(text)
                .font(.callout)
                .foregroundStyle(.primary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(tint.opacity(0.09))
        .clipShape(RoundedRectangle(cornerRadius: 8))
        .overlay(
            RoundedRectangle(cornerRadius: 8)
                .stroke(tint.opacity(0.25), lineWidth: 0.75)
        )
        .padding(.top, 6)
    }
}

// MARK: - 1. Getting Started

private struct GettingStartedSection: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HelpTitle(text: "Getting Started")
            HelpSubtitle(text: "DOpus is a native dual-pane file manager for macOS inspired by Directory Opus 4.")

            HelpBody(text: "Each pane displays an independent folder or archive listing. One pane is always Active (highlighted with an accent top bar and border) — commands such as copy, move, rename, new folder, and delete target the active pane and use the other pane as the destination.")

            HelpH2(text: "The two panes & tabs")
            HelpBullet(text: "Press Tab to switch the active pane and hand keyboard focus straight to the other file list.")
            HelpBullet(text: "Click any area of a pane (rows, header, or empty space) to activate it.")
            HelpBullet(text: "Single-click to select. Hold ⌘ to toggle individual rows or ⇧ to select a range.")
            HelpBullet(text: "Use ⌘T to open a new tab, ⌘W to close the active tab, and ⌘1–9 to switch tabs.")

            HelpH2(text: "Sidebar, drive strip & footer")
            HelpBullet(text: "Toggle the Favorites sidebar with ⌘B or the toolbar sidebar button. Click + to bookmark the active folder.")
            HelpBullet(text: "The Drive Strip at the bottom provides Parent (^), Home (⌂), and buttons for every mounted volume.")
            HelpBullet(text: "The status footer also displays live CPU and memory usage (toggle in Settings → General).")

            HelpH2(text: "Core workflows")
            HelpBullet(text: "Transfers: F5 copies and F6 moves selected items to the other pane with streaming byte-level progress and Esc cancel.")
            HelpBullet(text: "Power tools: Batch Multi-Rename (⌘⇧R), Compare & Sync Panes (⌘D), Get Info Inspector (⌘I), and Folder Sizes (⇧Space).")
            HelpBullet(text: "Archives, Search & Network: Browse/extract .zip/.tar/.7z archives, run Spotlight/content search (🔍) and Feed to Pane, flatten folders via Branch View (⌘⇧B), and mount network shares (⌘K).")
            HelpBullet(text: "Quick jump & command line: Open Directory Hotlist (⌘J) or toggle the interactive bottom Command Bar (⌘⇧L).")
            HelpBullet(text: "Button bar: 4 rows × 10 customizable slots mapped to F1–F10, ⇧F1–F10, ⌥F1–F10, and ⌃F1–F10.")
            HelpBullet(text: "Automation & AI: Bundled dopus CLI, stdio MCP server (9 tools), Shortcuts App Intents, and AppleScript (DOpus.sdef).")
        }
    }
}

// MARK: - 2. Keyboard Shortcuts (dynamic)

private struct ShortcutsSection: View {
    @ObservedObject private var store = KeyBindingsStore.shared

    private let categories = ["File Operations", "Selection", "Navigation"]

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HelpTitle(text: "Keyboard Shortcuts")
            HelpSubtitle(text: "Command bindings below update live from your current Settings → Shortcuts (⌘,) configuration.")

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
                                if let binding = store.bindings[cmd] {
                                    KeyBadge(label: binding.displayString)
                                } else {
                                    Text("Unassigned")
                                        .foregroundStyle(.tertiary)
                                        .font(.callout)
                                }
                            }
                            .padding(.vertical, 6)
                            Divider()
                        }
                    }
                }
            }

            HelpH2(text: "App & window shortcuts")
            VStack(spacing: 0) {
                HelpKeyRow(label: "Switch active pane & focus file list", key: "Tab")
                HelpKeyRow(label: "New tab in active pane", key: "⌘T")
                HelpKeyRow(label: "Close tab (or window if only one tab)", key: "⌘W")
                HelpKeyRow(label: "Switch to tab 1–9", key: "⌘1–9")
                HelpKeyRow(label: "Toggle Favorites sidebar", key: "⌘B")
                HelpKeyRow(label: "Directory Hotlist quick jump", key: "⌘J")
                HelpKeyRow(label: "Branch View (flatten subfolders)", key: "⌘⇧B")
                HelpKeyRow(label: "Toggle interactive command bar", key: "⌘⇧L")
                HelpKeyRow(label: "Show / hide hidden files (dotfiles)", key: "⌘⇧.")
                HelpKeyRow(label: "Compare & Sync panes (recursive + mirror)", key: "⌘D")
                HelpKeyRow(label: "Side-by-side diff of selected files", key: "⌘⌥D")
                HelpKeyRow(label: "Get Info inspector", key: "⌘I")
                HelpKeyRow(label: "Browse Network popover", key: "⌘K")
                HelpKeyRow(label: "Batch Multi-Rename", key: "⌘⇧R")
                HelpKeyRow(label: "Calculate folder sizes (selected or all)", key: "⇧Space")
                HelpKeyRow(label: "Toggle native Quick Look panel", key: "Space")
                HelpKeyRow(label: "Built-in File Viewer (Text / Hex / Image)", key: "F4")
                HelpKeyRow(label: "Trigger Button Bar rows 1–4", key: "F1–F10 / ⇧ / ⌥ / ⌃")
                HelpKeyRow(label: "Cancel running transfer", key: "Esc")
                HelpKeyRow(label: "Open Settings", key: "⌘,")
                HelpKeyRow(label: "Open Help", key: "⌘⇧/")
            }

            HelpCallout(
                icon: "info.circle",
                tint: .accentColor,
                text: "Precedence: customized Button Bar slots override default bindings, then Settings → Shortcuts, then default F-key slots. Tab, ⌘T, ⌘W, ⌘B, ⌘J, ⌘K, ⌘D, ⌘I, ⌘⇧B, ⌘⇧L, ⌘⇧R, ⌘⇧., ⌘,, ⌘⇧/, ⇧Space, Esc, and ⌘1–9 are reserved."
            )
        }
    }
}

// MARK: - 3. Navigation & Columns

private struct NavigationColumnsSection: View {
    @ObservedObject private var store = KeyBindingsStore.shared

    private func binding(_ cmd: PaneCommand) -> String {
        store.bindings[cmd]?.displayString ?? "—"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HelpTitle(text: "Navigation & Columns")
            HelpSubtitle(text: "Move quickly through folders, tabs, bookmarks, and customize every column per pane.")

            HelpH2(text: "Address bar & path autocomplete")
            HelpBullet(text: "Type any absolute or ~-relative path and press ↩ to jump straight there.")
            HelpBullet(text: "As you type, a live autocomplete menu lists matching files and folders (hidden entries included).")
            HelpBullet(text: "Use ↓ / ↑ to highlight a suggestion, ↩ to accept (directories append / so you can keep drilling down), or Esc to dismiss.")
            HelpBullet(text: "Click the folder icon to open a native folder picker, or the arrow button to go to the typed path.")

            HelpH2(text: "Pinned parent row (..) & history")
            HelpBullet(text: "Every folder and archive view pins a '..' row at the top (omitted at /) so you can double-click or press ↩ to move up.")
            HelpBullet(text: "Going up automatically selects the folder or archive you just exited.")
            HelpBullet(text: "Use ← / → buttons or \(binding(.goBack)) / \(binding(.goForward)) for history, and ↑ or \(binding(.navigateUp)) for parent.")

            HelpH2(text: "Tabs & Favorites sidebar")
            HelpBullet(text: "Each tab keeps its own path, history, selection, sort order, and quick filter.")
            HelpBullet(text: "In the Favorites sidebar (⌘B), click + to bookmark the active folder, drag to reorder, or right-click to remove.")
            HelpBullet(text: "You can also right-click any folder row → Add to Favorites.")

            HelpH2(text: "Quick filter & Drive Strip")
            HelpBullet(text: "The Quick Filter field filters rows in real time by name or kind; footer counts show displayed / total.")
            HelpBullet(text: "The Drive Strip shows ^ (Parent), ⌂ (Home), and all mounted volumes (auto-updates on mount/unmount).")

            HelpH2(text: "Editable, persistent columns")
            HelpBullet(text: "Available columns: Name (always visible), Kind, Size, Modified, Git, Drag Handle, plus optional hidden-by-default Created, Extension, Permissions, and Tags.")
            HelpBullet(text: "Click any column header to sort ascending/descending. Sort order persists per pane.")
            HelpBullet(text: "Right-click any column header to show/hide columns, drag headers to reorder, and drag dividers to resize.")
            HelpBullet(text: "Left and right panes store independent column widths so resizing one never fights the other. Reset defaults in Settings → Appearance.")

            HelpH2(text: "Hidden files, Git badges & icon styles")
            HelpBullet(text: "Toggle dotfiles with ⌘⇧. or Settings → General → Show hidden files.")
            HelpBullet(text: "Git repositories show live status badges (Modified, Staged, Untracked, Conflicted, Deleted, Renamed). Toggle in Settings → General.")
            HelpBullet(text: "Choose SF Symbols, Native macOS Icons, or cached async Quick Look Thumbnails in Settings → Appearance → File list icons.")
        }
    }
}

// MARK: - 4. File Operations & Preview

private struct FileOperationsSection: View {
    @ObservedObject private var store = KeyBindingsStore.shared

    private func binding(_ cmd: PaneCommand) -> String {
        store.bindings[cmd]?.displayString ?? "—"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HelpTitle(text: "File Operations & Preview")
            HelpSubtitle(text: "Everyday file management, Finder tags, Quick Look, text/hex/image viewer, and folder sizes.")

            HelpH2(text: "Create, rename & delete")
            HelpBullet(text: "New Folder (\(binding(.newFolder))): prompts for a name, creates the folder in the active pane, and selects it.")
            HelpBullet(text: "Inline Rename (\(binding(.rename)) or context menu → Rename): edits the filename directly in the table. Press ↩ to commit or Esc to cancel.")
            HelpBullet(text: "Move to Trash (\(binding(.moveToTrash)) or F8): moves single or multiple selected items to Trash. Confirmation can be toggled in Settings → Transfers.")
            HelpBullet(text: "Delete Permanently… (context menu): bypasses the Trash and removes items immediately after an irreversible confirmation prompt.")

            HelpH2(text: "Duplicate, compress & Finder actions")
            HelpBullet(text: "Duplicate creates a sibling copy with \" copy\" appended.")
            HelpBullet(text: "Compress creates a .zip archive next to the item.")
            HelpBullet(text: "Copy copies file references to the clipboard; Copy Path / Copy N Paths copies POSIX paths separated by newlines.")
            HelpBullet(text: "Open in Finder reveals the item inside a Finder window.")

            HelpH2(text: "Selection & Finder tags")
            HelpBullet(text: "⌘-click toggles individual rows; ⇧-click selects a range.")
            HelpBullet(text: "Selection commands (Select All, Invert Selection, Select by Extension) are on button bar row 2 (⇧F5–⇧F7) and can also be bound in Settings → Shortcuts.")
            HelpBullet(text: "Finder Tags show colored dots next to filenames and in the optional Tags column. Use context menu → Tags on single or multiple items to toggle Red, Orange, Yellow, Green, Blue, Purple, Gray, or Clear Tags.")

            HelpH2(text: "Previewing files & folder sizes")
            HelpBullet(text: "Quick Look (\(binding(.quickLook)) / F3): toggles the native in-process QLPreviewPanel. It updates live as you move through files.")
            HelpBullet(text: "File Viewer (\(binding(.viewFile))): opens a built-in sheet with Text view (up to 2 MB), Hex dump (up to 256 KB), and Image preview.")
            HelpBullet(text: "Folder Size Calculation (⇧Space or context menu → Calculate Folder Size): computes recursive sizes asynchronously for selected folders (or all folders in view) and displays them in the sortable Size column.")
        }
    }
}

// MARK: - 5. Transfers & Queue

private struct TransfersQueueSection: View {
    @ObservedObject private var store = KeyBindingsStore.shared

    private func binding(_ cmd: PaneCommand) -> String {
        store.bindings[cmd]?.displayString ?? "—"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HelpTitle(text: "Transfers & Queue")
            HelpSubtitle(text: "Reliable streaming copy and move engine with conflict handling and live cancellation.")

            HelpH2(text: "Copy & move between panes")
            HelpBullet(text: "Copy (\(binding(.copyToOther))) streams selected items from the active pane into the other pane using 1 MB chunks, preserving metadata and displaying live MB / MB and % progress.")
            HelpBullet(text: "Move (\(binding(.moveToOther))) handles same-volume moves cleanly and falls back to streaming copy + delete across volumes (EXDEV).")
            HelpBullet(text: "Symlinks are preserved properly, and overwrites stage atomically so failed transfers do not leave half-written files.")
            HelpBullet(text: "Archive panes are read-only — Copy (F5) extracts selected archive entries to the other pane; Move (F6) is blocked.")

            HelpH2(text: "Drag & drop")
            HelpBullet(text: "Drag rows using the row drag handle or drag from Finder into either pane to copy.")
            HelpBullet(text: "Hold ⌘ while dropping to move instead of copying.")
            HelpBullet(text: "Dragging files out of DOpus into Finder or other macOS apps is also supported.")

            HelpH2(text: "Conflict policies")
            HelpBody(text: "Choose the default behavior in Settings → Transfers:")
            HelpBullet(text: "Ask — prompts before transferring so you can pick Overwrite, Skip, Rename, or Cancel.")
            HelpBullet(text: "Overwrite — replaces existing destination files.")
            HelpBullet(text: "Skip — leaves destination files untouched.")
            HelpBullet(text: "Rename — saves incoming items with a numeric suffix (for example, file (1).txt).")

            HelpH2(text: "Operations queue & cancellation")
            HelpBullet(text: "When an operation runs or completes, the Compact Operation Strip appears above the footer with progress and item counts.")
            HelpBullet(text: "Click the strip chevron to expand the Operations Drawer for full progress bars, shell command output, and per-operation Cancel / Dismiss buttons.")
            HelpBullet(text: "Press Esc anytime to cancel the first running transfer.")

            HelpCallout(
                icon: "shield.checkmark",
                tint: .green,
                text: "Same-path guard: copying or moving when source and destination point to the exact same directory is blocked automatically to prevent accidental overwrites."
            )
        }
    }
}

// MARK: - 6. Batch Rename, Compare & Info

private struct PowerToolsSection: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HelpTitle(text: "Batch Rename, Compare & Info")
            HelpSubtitle(text: "High-power tools for renaming hundreds of files safely, syncing directories, and inspecting metadata & hashes.")

            HelpH2(text: "Batch Multi-Rename  (⌘⇧R or context menu)")
            HelpBullet(text: "Select one or more items and press ⌘⇧R (or right-click → Batch Rename…).")
            HelpBullet(text: "Pattern tokens:")
            VStack(spacing: 0) {
                HelpTokenRow(code: "[N]", description: "Original filename without extension")
                HelpTokenRow(code: "[E]", description: "Original file extension (without dot)")
                HelpTokenRow(code: "[C]", description: "Auto-incrementing counter (configure start, step, and zero-padding)")
                HelpTokenRow(code: "[P]", description: "Parent folder name")
            }
            HelpBullet(text: "Supports prefix/suffix, extension override, case transforms (unchanged, lowercase, uppercase, Title Case), and plain or regex Find & Replace.")
            HelpBullet(text: "Live preview highlights changed names and flags duplicate/existing target conflicts before applying.")
            HelpBullet(text: "Two-phase swap-safe apply handles cyclic renames (for example A ↔ B) cleanly, with one-click Undo for the last batch.")

            HelpH2(text: "Compare & Sync Panes  (⌘D or toolbar) & Text Diff  (⌘⌥D)")
            HelpBullet(text: "Compares left and right pane directories side-by-side with optional Subfolders (recursive), Exclude glob filters (.git, .DS_Store, *.log), and SHA-256 verification.")
            HelpBullet(text: "Select/deselect individual rows, enable Mirror (Delete Orphans) to Trash orphan items after confirmation, or click Diff (or ⌘⌥D with one file selected in each pane) for a synchronized side-by-side text diff (⌥↓ / ⌥↑).")

            HelpH2(text: "Get Info Inspector  (⌘I or context menu)")
            HelpBullet(text: "Displays file type, location, dates, symlink target, recursive folder size & item count, and extended attributes (xattr).")
            HelpBullet(text: "Live 3×3 POSIX chmod permission matrix (Owner / Group / Other × Read / Write / Execute) with octal readout.")
            HelpBullet(text: "Interactive Finder Tags toggles right inside the inspector.")
            HelpBullet(text: "Streaming CryptoKit SHA-256 and MD5 checksum calculation plus a paste-to-verify field that confirms whether a hash matches.")
        }
    }
}

// MARK: - 7. Archives, Search & Network

private struct ArchivesSearchNetworkSection: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HelpTitle(text: "Archives, Search & Network")
            HelpSubtitle(text: "Browse archives like folders, search by Spotlight or file contents, and mount LAN shares directly.")

            HelpH2(text: "Archive browsing & extraction")
            HelpBullet(text: "Supported formats: .zip, .tar, .tar.gz / .tgz, .tar.bz2 / .tbz2, .tar.xz / .txz, and .7z.")
            HelpBullet(text: "Double-click an archive (or right-click → Browse Archive) to open it as a virtual folder (nested archives supported). Open .zip archives are writable: F5 adds files, F7 creates folders, F2 renames, and F8/context menu removes entries atomically.")
            HelpBullet(text: "Right-click any file → Split / Combine… to split large files into .001/.002 parts with a SHA-256 manifest, or recombine and verify them.")
            HelpBullet(text: "Extract selected items with F5 (to the other pane) or right-click → Extract to Other Pane / Extract Here.")
            HelpBullet(text: "Extraction protects against Zip Slip path traversal. Navigate up or press ↩ on '..' to return to the parent folder.")
            HelpBullet(text: "Create new .zip archives from any file or folder via right-click → Compress.")

            HelpH2(text: "Spotlight & content search  (🔍)")
            HelpBullet(text: "Click the magnifying glass icon next to Quick Filter to expand the search panel inside either pane.")
            HelpBullet(text: "Filename (Spotlight) mode uses macOS MDQuery for instant indexed filename searches.")
            HelpBullet(text: "Content mode runs a recursive literal or regex search (toggle Regex) with line numbers and surrounding context lines.")
            HelpBullet(text: "Results stream live with a Cancel button and empty-match state. Click any result to navigate directly, or click Feed to Pane to load matches into the active pane for bulk copy, move, rename, or delete.")
            HelpBullet(text: "Press ⌘⇧B to toggle Branch View, flattening files across nested subfolders with relative paths shown beside each filename. Press Esc or click Exit to return.")

            HelpH2(text: "Browse Network  (⌘K or toolbar)")
            HelpBullet(text: "Opens a popover showing mounted network shares (with quick navigate & Eject buttons).")
            HelpBullet(text: "Live Bonjour LAN discovery finds SMB (_smb._tcp), AFP (_afpovertcp._tcp), and WebDAV (_webdav._tcp) servers.")
            HelpBullet(text: "Enter a server URL (for example smb://server/share) in Connect to Server to mount via native NetFS directly into the active pane.")
            HelpBullet(text: "Previously mounted servers are saved under Recent Servers for one-click reconnection.")
        }
    }
}

// MARK: - 8. Button Bar & Shell Tokens

private struct ButtonBarTokensSection: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HelpTitle(text: "Button Bar & Shell Tokens")
            HelpSubtitle(text: "A programmable 4 × 10 function-key bar supporting built-in commands, navigation shortcuts, and chained shell templates.")

            HelpH2(text: "Layout & default rows")
            HelpBullet(text: "Displays 1–4 visible rows (configure in Settings → Appearance → Button bar rows).")
            HelpBullet(text: "Row 1 (F1–F10): Rename, View (Quick Look), Edit/Inspect (File Viewer), Copy, Move, New Dir, Delete.")
            HelpBullet(text: "Row 2 (⇧F1–F10): Up, Back, Forward, Open, Select All, Invert, Same Extension.")
            HelpBullet(text: "Row 3 (⌥F1–F10): Quick navigate to Home, Desktop, Documents, and Downloads.")
            HelpBullet(text: "Row 4 (⌃F1–F10): Read-only shell examples — Terminal Here, List Files, Disk Usage, Git Status, File Info, SHA-256.")

            HelpH2(text: "Customizing slots")
            HelpBullet(text: "Right-click any button → Edit to change its label, optional color tint, and action type (None, Built-in, Navigate, or Shell).")
            HelpBullet(text: "Shell slots support multi-line command chaining (commands run sequentially and stop on the first failure) and a \"Run in new Terminal window\" toggle.")
            HelpBullet(text: "Right-click → Clear empties a single slot; Reset Row N restores defaults for that row.")
            HelpBullet(text: "All 40 slots persist in UserDefaults and sync automatically via iCloud Drive.")

            HelpH2(text: "Shell parameter tokens")
            HelpBody(text: "Expanded in a single left-to-right pass so substituted filenames are never re-expanded:")
            VStack(spacing: 0) {
                HelpTokenRow(code: "{f}", description: "First selected filename")
                HelpTokenRow(code: "{F}", description: "All selected filenames, space-separated and double-quoted")
                HelpTokenRow(code: "{p}", description: "First selected full POSIX path")
                HelpTokenRow(code: "{P}", description: "All selected full paths, space-separated and double-quoted")
                HelpTokenRow(code: "{s}", description: "Source (active) pane directory path")
                HelpTokenRow(code: "{d}", description: "Destination (inactive) pane directory path")
                HelpTokenRow(code: "{n}", description: "Last path component of the source directory")
                HelpTokenRow(code: "{e}", description: "File extension of first selected item (including dot)")
                HelpTokenRow(code: "{b}", description: "Basename without extension of first selected item")
                HelpTokenRow(code: "{~}", description: "User home directory path")
                HelpTokenRow(code: "{v:name}", description: "Custom variable defined in Settings → Scripting")
                HelpTokenRow(code: "{r} / {r:Prompt}", description: "Prompts the user for input before running the command")
                HelpTokenRow(code: "{{ / }}", description: "Literal { or } character (escaped brace)")
            }

            HelpCallout(
                icon: "lightbulb",
                tint: .orange,
                text: "Example: tar -czf \"{d}/{r:Archive name}.tar.gz\" -C \"{s}\" {F}"
            )
        }
    }
}

// MARK: - 9. Automation, CLI & AI (MCP)

private struct AutomationCLISection: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HelpTitle(text: "Automation, CLI & AI (MCP)")
            HelpSubtitle(text: "Drive DOpus from Terminal, AI coding agents over MCP, Shortcuts/Siri, and AppleScript/JXA.")

            HelpH2(text: "Companion CLI  (dopus)")
            HelpBody(text: "Bundled inside the app at /Applications/DOpus.app/Contents/Helpers/dopus. Link it into your PATH with make install-cli.")
            VStack(spacing: 0) {
                HelpTokenRow(code: "dopus open <l> [r]", description: "Navigate left/right panes (supports --select <name>)")
                HelpTokenRow(code: "dopus context", description: "Print live dual-pane state as JSON from the running app")
                HelpTokenRow(code: "dopus inspect <path>", description: "Inspect metadata, tags, xattrs, and folder size (--hash, --ui)")
                HelpTokenRow(code: "dopus compare <l> <r>", description: "Compare two directories (--checksum for SHA-256, --ui)")
                HelpTokenRow(code: "dopus search <query>", description: "Spotlight or content search (--in <dir>, --mode, --limit)")
                HelpTokenRow(code: "dopus archive ...", description: "list <archive> | extract <archive> <dest> | create <out.zip> <src...>")
                HelpTokenRow(code: "dopus rename-preview", description: "Dry-run batch rename preview with conflict detection (--ui)")
                HelpTokenRow(code: "dopus quicklook <p...>", description: "Toggle Quick Look panel in the running DOpus window")
                HelpTokenRow(code: "dopus mcp", description: "Run the stdio JSON-RPC 2.0 MCP server for AI agents")
            }

            HelpH2(text: "Built-in MCP server setup")
            HelpBody(text: "Connect any MCP-compatible client (Antigravity, Claude, Cursor, Codex, etc.) using this configuration:")
            HelpCodeBlock(code: """
{
  "mcpServers": {
    "dopus": {
      "command": "/Applications/DOpus.app/Contents/Helpers/dopus",
      "args": ["mcp"]
    }
  }
}
""")
            HelpBody(text: "Live UI actions communicate over a user-private (0600) Unix domain socket at ~/Library/Caches/DOpus/dopus.sock (override with DOPUS_IPC_SOCKET).")

            HelpH2(text: "Available MCP tools (9)")
            VStack(spacing: 0) {
                HelpTokenRow(code: "dopus_get_context", description: "Read active pane, paths, selections, tabs, ops state, and mounted shares")
                HelpTokenRow(code: "dopus_navigate", description: "Navigate left, right, or active pane and optionally select a file")
                HelpTokenRow(code: "dopus_compare", description: "Compare two directories with optional SHA-256 and UI sheet")
                HelpTokenRow(code: "dopus_search", description: "Spotlight filename search or recursive content search")
                HelpTokenRow(code: "dopus_inspect", description: "Metadata, folder size, permissions, tags, xattrs, SHA-256/MD5")
                HelpTokenRow(code: "dopus_archive", description: "List, Zip-Slip-safe extract, or create archives")
                HelpTokenRow(code: "dopus_batch_rename_preview", description: "Dry-run preview + optional GUI review (never renames silently)")
                HelpTokenRow(code: "dopus_transfer", description: "Copy/move safely; queues in DOpus when running so you can Esc-cancel")
                HelpTokenRow(code: "dopus_quicklook", description: "Toggle Quick Look in the running DOpus window")
            }

            HelpH2(text: "Shortcuts, Siri & AppleScript")
            HelpBullet(text: "App Intents (Shortcuts & Siri): Copy Files, Move Files, Delete Files, Navigate, Search Files (Spotlight), and Create Archive (.zip).")
            HelpBullet(text: "AppleScript dictionary (DOpus.app/Contents/Resources/DOpus.sdef): copy files, move files, delete files, make directory, navigate, and search files.")
        }
    }
}

// MARK: - 10. Settings, File Types & Sync

private struct SettingsSyncSection: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HelpTitle(text: "Settings, File Types & Sync")
            HelpSubtitle(text: "Configure every aspect of DOpus in Settings (⌘,) and roam preferences across your Macs via iCloud Drive.")

            HelpH2(text: "Settings sections")
            HelpBullet(text: "General: operation log, system status footer, selected summary, folders before files, hidden files (⌘⇧.), Git status badges, and opt-in Menu Bar quick-access icon.")
            HelpBullet(text: "Appearance: file list icon style (SF Symbols / Native macOS Icons / Quick Look Thumbnails), button bar rows (1–4), and table column visibility + Reset.")
            HelpBullet(text: "Transfers: default conflict policy (Ask, Overwrite, Skip, Rename) and Move to Trash confirmation.")
            HelpBullet(text: "Shortcuts: interactive key recorder with reserved-shortcut protection and per-command or full reset.")
            HelpBullet(text: "File Types: priority-ordered custom open rules by extension or filename glob.")
            HelpBullet(text: "Scripting: custom {v:name} environment variables, Shortcuts App Intents overview, and AppleScript/JXA notes.")

            HelpH2(text: "Custom file type rules")
            HelpBullet(text: "Evaluated top-to-bottom whenever you double-click or press ↩ on a file.")
            HelpBullet(text: "Actions: Open With App (bundle ID + app picker), Run Shell Command (supports all shell tokens), Quick Look, or Treat as Archive.")
            HelpBullet(text: "If no rule matches, DOpus falls back to built-in archive browsing or the default macOS application.")

            HelpH2(text: "iCloud Drive settings sync")
            HelpBullet(text: "Synced automatically via ~/Library/Mobile Documents/com~apple~CloudDocs/DOpus/dopus-settings.json (no extra entitlements required).")
            HelpBullet(text: "Syncs preferences, favorites, button bar layout, shell variables, file type rules, keyboard shortcuts, and column customization.")
            HelpBullet(text: "Last-visited pane paths and per-pane sort orders remain local to each Mac.")

            HelpH2(text: "System diagnostics")
            HelpBody(text: "All subsystems log under com.rvandlik.dopus (categories: navigation, file-system, watcher, sync, operations). Stream live logs in Terminal:")
            HelpCodeBlock(code: "log stream --predicate 'subsystem == \"com.rvandlik.dopus\"' --level info")
        }
    }
}
