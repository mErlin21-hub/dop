import DOpusCore
import SwiftUI
import AppKit

struct FileListPaneView: View {
    let title: String
    @ObservedObject var viewModel: PaneViewModel
    let isActive: Bool
    let onActivate: () -> Void
    let onDropProviders: ([NSItemProvider]) -> Bool
    var onOpenEntry: ((FileEntry) -> Void)? = nil

    @State private var lastSelectedID: String?
    @FocusState private var pathFocused: Bool
    @State private var suggestionIndex: Int = -1
    @State private var showSearch: Bool = false

    @AppStorage("settings.showSelectedSummary") private var showSelectedSummary = true
    @AppStorage("settings.confirmMoveToTrash") private var confirmMoveToTrash = true

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if !title.isEmpty {
                HStack(spacing: 8) {
                    Text(title)
                        .font(.headline)
                    if isActive {
                        Text("Active")
                            .font(.caption2)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 2)
                            .background(Color.accentColor.opacity(0.2))
                            .clipShape(Capsule())
                    }
                }
            }

            HStack(spacing: 8) {
                Button {
                    Task { await viewModel.goBack() }
                } label: {
                    Image(systemName: "chevron.left")
                }
                .help("Back")
                .disabled(!viewModel.canGoBack)

                Button {
                    Task { await viewModel.goForward() }
                } label: {
                    Image(systemName: "chevron.right")
                }
                .help("Forward")
                .disabled(!viewModel.canGoForward)

                Button {
                    Task { await viewModel.goUp() }
                } label: {
                    Image(systemName: "arrow.up")
                }
                .help("Up")

                Button {
                    guard let selectedDirectoryEntry else { return }
                    Task { await viewModel.openEntryIfDirectory(selectedDirectoryEntry) }
                } label: {
                    Image(systemName: "arrow.turn.down.right")
                }
                .help("Open Selected Folder")
                .disabled(selectedDirectoryEntry == nil)

                Button {
                    if let picked = pickFolder() {
                        Task { await viewModel.navigate(to: picked) }
                    }
                } label: {
                    Image(systemName: "folder")
                }
                .help("Choose Folder")

                TextField("Path", text: $viewModel.pathText)
                        .textFieldStyle(.roundedBorder)
                        .focused($pathFocused)
                        .onSubmit {
                            let sug = viewModel.pathSuggestions
                            if suggestionIndex >= 0 && suggestionIndex < sug.count {
                                applyCompletion(sug[suggestionIndex])
                            } else {
                                viewModel.clearPathSuggestions()
                                suggestionIndex = -1
                                Task { await viewModel.navigateToCurrentPathField() }
                            }
                        }
                        .onChange(of: viewModel.pathText) {
                            if pathFocused {
                                viewModel.computePathSuggestions()
                                suggestionIndex = -1
                            }
                        }
                        .onChange(of: pathFocused) { _, focused in
                            if !focused {
                                DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
                                    viewModel.clearPathSuggestions()
                                    suggestionIndex = -1
                                }
                            }
                        }
                        .onKeyPress(.downArrow) {
                            let cap = min(viewModel.pathSuggestions.count, 10)
                            guard cap > 0 else { return .ignored }
                            suggestionIndex = min(suggestionIndex + 1, cap - 1)
                            return .handled
                        }
                        .onKeyPress(.upArrow) {
                            guard !viewModel.pathSuggestions.isEmpty else { return .ignored }
                            if suggestionIndex > 0 { suggestionIndex -= 1 }
                            else { suggestionIndex = -1 }
                            return .handled
                        }
                        .onKeyPress(.escape) {
                            viewModel.clearPathSuggestions()
                            suggestionIndex = -1
                            return .handled
                        }
                        .overlay(alignment: .topLeading) {
                            if pathFocused && !viewModel.pathSuggestions.isEmpty {
                                PathCompletionList(
                                    suggestions: viewModel.pathSuggestions,
                                    selectedIndex: $suggestionIndex,
                                    onSelect: { applyCompletion($0) }
                                )
                                .offset(y: 28)
                            }
                        }

                Button("Load") {
                    Task { await viewModel.navigateToCurrentPathField() }
                }
            }
            .zIndex(1)

            HStack(spacing: 8) {
                TextField("Quick filter", text: $viewModel.quickFilter)
                    .textFieldStyle(.roundedBorder)
                    .frame(maxWidth: 200)

                Button(action: { showSearch.toggle() }) {
                    Image(systemName: "magnifyingglass")
                        .foregroundColor(showSearch ? .accentColor : .secondary)
                }
                .help("Toggle Search")

                Spacer()

                Text("Folders: \(viewModel.folderCount)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Text("Files: \(viewModel.fileCount)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Text("Bytes: \(ByteCountFormatter.string(fromByteCount: viewModel.totalFileByteCount, countStyle: .file))")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            if showSearch {
                Divider()
                    .padding(.vertical, 4)
                SearchUIView(paneVM: viewModel)
                    .frame(height: 150)
                Divider()
                    .padding(.vertical, 4)
            }

            if let errorMessage = viewModel.errorMessage {
                Text(errorMessage)
                    .font(.caption)
                    .foregroundStyle(.red)
            }

            Table(viewModel.displayedEntries, selection: $viewModel.selectedIDs, sortOrder: $viewModel.sortDescriptors) {
                TableColumn("") { entry in
                    Image(systemName: "line.3.horizontal")
                        .foregroundStyle(.tertiary)
                        .help("Drag")
                        .onDrag {
                            NSItemProvider(object: entry.url as NSURL)
                        }
                }
                .width(min: 20, ideal: 24, max: 28)

                TableColumn("Name", value: \.name) { entry in
                    Group {
                        if entry.id == viewModel.renamingID {
                            InlineRenameField(viewModel: viewModel)
                        } else {
                            HStack(spacing: 6) {
                                Image(systemName: entry.isDirectory ? "folder.fill" : "doc")
                                    .foregroundStyle(entry.isDirectory ? .yellow : .secondary)
                                Text(entry.name)
                                    .lineLimit(1)
                            }
                            .accessibilityElement(children: .combine)
                            .accessibilityLabel(accessibilityLabel(for: entry))
                            .accessibilityHint(entry.isDirectory ? "Folder. Double-tap to open." : "File. Double-tap to open.")
                            .contextMenu {
                                if entry.isDirectory {
                                    Button("Open Folder") { open(entry) }
                                    Button("Add to Favorites") {
                                        FavoritesStore.shared.add(path: entry.url.path)
                                    }
                                } else {
                                    Button("Open") { open(entry) }
                                    Button("Quick Look") { quickLook(entry) }
                                }

                                Button("Open in Finder") {
                                    NSWorkspace.shared.activateFileViewerSelecting([entry.url])
                                }

                                Divider()

                                Button("Copy") {
                                    let pasteboard = NSPasteboard.general
                                    pasteboard.clearContents()
                                    pasteboard.writeObjects([entry.url as NSURL])
                                }

                                Button("Duplicate") {
                                    Task { await viewModel.duplicate(entry) }
                                }

                                Button("Compress \"\(entry.name)\"") {
                                    Task { await viewModel.compress(entry) }
                                }

                                Divider()

                                Button("Rename") {
                                    viewModel.startInlineRename(entry)
                                }

                                Button("Move to Trash") {
                                    moveToTrash(entry)
                                }

                                Divider()

                                Button("Copy Path") {
                                    let pasteboard = NSPasteboard.general
                                    pasteboard.clearContents()
                                    pasteboard.setString(entry.url.path, forType: .string)
                                }
                            }
                        }
                    }
                }
                .width(min: 180, ideal: 320)

                TableColumn("Kind", value: \.kindText) { entry in
                    Text(entry.kindText)
                        .foregroundStyle(.secondary)
                }
                .width(min: 100, ideal: 140)

                TableColumn("Size", value: \.size) { entry in
                    Text(entry.sizeText)
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, alignment: .trailing)
                }
                .width(min: 90, ideal: 120)

                TableColumn("Modified", value: \.sortableModificationDate) { entry in
                    Text(entry.modifiedText)
                        .foregroundStyle(.secondary)
                }
                .width(min: 130, ideal: 170)

                TableColumn("Git") { entry in
                    GitStatusBadge(entry: entry)
                        .accessibilityLabel(entry.gitStatusText.isEmpty ? "No Git changes" : "Git: \(entry.gitStatusText)")
                }
                .width(min: 70, ideal: 110, max: 140)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .onDrop(of: ["public.file-url"], isTargeted: nil, perform: onDropProviders)
            .onChange(of: viewModel.sortDescriptors) { _, _ in
                viewModel.saveSortState()
            }
            .onChange(of: viewModel.selectedIDs) { _, newValue in
                guard let selectedID = newValue.first else {
                    lastSelectedID = nil
                    Task {
                        await DebugEventLogger.shared.log(category: "pane", action: "selection-cleared")
                    }
                    return
                }
                let name = viewModel.displayedEntries.first(where: { $0.id == selectedID })?.name ?? selectedID
                Task {
                    await DebugEventLogger.shared.log(
                        category: "pane",
                        action: "selection-changed",
                        payload: ["name": name, "id": selectedID]
                    )
                }
                onActivate()
                lastSelectedID = selectedID
            }

            HStack {
                Text(viewModel.currentURL.path)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .onTapGesture {
                        onActivate()
                    }
                Spacer()
                Text("\(viewModel.displayedEntries.count)/\(viewModel.entries.count) items | \(viewModel.selectedIDs.count) selected | \(ByteCountFormatter.string(fromByteCount: viewModel.selectedByteCount, countStyle: .file))")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            if showSelectedSummary && !selectedNamesSummary.isEmpty {
                Text("Selected: \(selectedNamesSummary)")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(10)
        .background(isActive ? Color.accentColor.opacity(0.08) : Color.secondary.opacity(0.05))
        .overlay(
            RoundedRectangle(cornerRadius: 10)
                .stroke(isActive ? Color.accentColor : Color.secondary.opacity(0.3), lineWidth: isActive ? 2 : 1)
        )
        .clipShape(RoundedRectangle(cornerRadius: 10))
        .accessibilityElement(children: .contain)
        .accessibilityLabel("\(title.isEmpty ? "File" : title) pane\(isActive ? ", active" : "")")
        .accessibilityHint("\(viewModel.folderCount) folders, \(viewModel.fileCount) files at \(viewModel.currentURL.lastPathComponent)")
    }

    private func pickFolder() -> URL? {
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = false
        panel.canCreateDirectories = true
        panel.prompt = "Open"
        return panel.runModal() == .OK ? panel.url : nil
    }

    private func accessibilityLabel(for entry: FileEntry) -> String {
        var parts: [String] = [entry.name, entry.isDirectory ? "folder" : "file"]
        if !entry.isDirectory {
            parts.append(ByteCountFormatter.string(fromByteCount: entry.size, countStyle: .file))
        }
        if let status = entry.gitStatus, status != .unmodified {
            parts.append("Git \(entry.gitStatusText)")
        }
        return parts.joined(separator: ", ")
    }

    private var selectedDirectoryEntry: FileEntry? {
        guard let id = viewModel.selectedIDs.first,
              let entry = viewModel.displayedEntries.first(where: { $0.id == id }),
              entry.isDirectory else {
            return nil
        }
        return entry
    }

    private var selectedNamesSummary: String {
        let names = viewModel.displayedEntries
            .filter { viewModel.selectedIDs.contains($0.id) }
            .map(\.name)

        guard !names.isEmpty else { return "" }
        if names.count <= 3 {
            return names.joined(separator: ", ")
        }
        return names.prefix(3).joined(separator: ", ") + " +\(names.count - 3) more"
    }

    private func open(_ entry: FileEntry) {
        if let onOpenEntry {
            onOpenEntry(entry)
            return
        }
        if entry.isDirectory || viewModel.isArchive(entry) {
            Task { await viewModel.navigateTo(entry.url) }
            return
        }
        NSWorkspace.shared.open(entry.url)
    }

    private func quickLook(_ entry: FileEntry) {
        viewModel.quickLook(entry)
    }

    private func promptRename(_ entry: FileEntry) {
        let alert = NSAlert()
        alert.messageText = "Rename \(entry.name)"
        alert.informativeText = "Enter a new name:"
        alert.alertStyle = .informational
        alert.addButton(withTitle: "Rename")
        alert.addButton(withTitle: "Cancel")

        let textField = NSTextField(frame: NSRect(x: 0, y: 0, width: 280, height: 24))
        textField.stringValue = entry.name
        alert.accessoryView = textField

        if alert.runModal() == .alertFirstButtonReturn {
            Task { await viewModel.rename(entry, to: textField.stringValue) }
        }
    }

    private func moveToTrash(_ entry: FileEntry) {
        if confirmMoveToTrash {
            let alert = NSAlert()
            alert.messageText = "Move \(entry.name) to Trash?"
            alert.informativeText = "You can restore it later from Trash."
            alert.alertStyle = .warning
            alert.addButton(withTitle: "Move to Trash")
            alert.addButton(withTitle: "Cancel")

            guard alert.runModal() == .alertFirstButtonReturn else { return }
        }

        Task { await viewModel.moveToTrash(entry) }
    }

    private func applyCompletion(_ chosen: String) {
        viewModel.pathText = chosen
        suggestionIndex = -1
        if chosen.hasSuffix("/") {
            // Still a directory prefix — refresh suggestions so the user can drill deeper
            viewModel.computePathSuggestions()
        } else {
            viewModel.clearPathSuggestions()
            Task { await viewModel.navigateToCurrentPathField() }
        }
    }
}

// MARK: - Inline rename field

private struct InlineRenameField: View {
    @ObservedObject var viewModel: PaneViewModel
    @FocusState private var focused: Bool

    var body: some View {
        TextField("", text: $viewModel.renameText)
            .focused($focused)
            .onSubmit { Task { await viewModel.commitInlineRename() } }
            .onKeyPress(.escape) {
                viewModel.cancelInlineRename()
                return .handled
            }
            .onAppear { focused = true }
    }
}

// MARK: - Path autocomplete dropdown

private struct PathCompletionList: View {
    let suggestions: [String]
    @Binding var selectedIndex: Int
    let onSelect: (String) -> Void
    @Environment(\.colorScheme) private var colorScheme

    private var bgColor: Color {
        colorScheme == .dark ? Color(white: 0.13) : Color(white: 0.97)
    }
    private var borderColor: Color {
        colorScheme == .dark ? Color(white: 0.35) : Color(white: 0.6)
    }

    var body: some View {
        let capped = Array(suggestions.prefix(10))
        VStack(alignment: .leading, spacing: 0) {
            ForEach(0 ..< capped.count, id: \.self) { idx in
                CompletionRow(path: capped[idx], isSelected: idx == selectedIndex)
                    .onTapGesture { onSelect(capped[idx]) }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: 200, alignment: .topLeading)
        .background(bgColor)
        .clipShape(RoundedRectangle(cornerRadius: 6))
        .overlay(RoundedRectangle(cornerRadius: 6).stroke(borderColor, lineWidth: 1))
        .shadow(color: .black.opacity(0.45), radius: 8, y: 4)
    }
}

private struct CompletionRow: View {
    let path: String
    let isSelected: Bool

    var body: some View {
        Text(path)
            .font(.system(size: 12, design: .monospaced))
            .foregroundStyle(Color.primary)
            .lineLimit(1)
            .truncationMode(.head)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 8)
            .padding(.vertical, 5)
            .background(isSelected ? Color.accentColor.opacity(0.3) : Color.clear)
    }
}
