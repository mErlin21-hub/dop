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
    var onExtractToOtherPane: ((URL, [ArchiveEntry]) -> Void)? = nil
    var onExtractHere: ((URL, [ArchiveEntry]) -> Void)? = nil
    var onQuickLook: ((FileEntry) -> Void)? = nil
    var onViewFile: ((FileEntry) -> Void)? = nil
    var onGetInfo: ((FileEntry) -> Void)? = nil
    var onBatchRename: (([URL]) -> Void)? = nil
    var onCalculateFolderSizes: (([FileEntry]) -> Void)? = nil
    var onSplitCombine: ((FileEntry) -> Void)? = nil
    var focusToken: Int = 0
    var onRequestTableFocus: (() -> Void)? = nil
    var tableViewBox: WeakViewBox? = nil

    @FocusState private var pathFocused: Bool
    @State private var pathDraft: String = ""
    @State private var suggestionIndex: Int = -1
    @State private var showSearch: Bool = false

    @AppStorage("settings.showSelectedSummary") private var showSelectedSummary = true
    @AppStorage("settings.confirmMoveToTrash") private var confirmMoveToTrash = true
    @AppStorage("settings.fileIconStyle") private var fileIconStyleRaw = FileIconStyle.sfSymbols.rawValue
    @ObservedObject private var columnsStore = TableColumnsStore.shared

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            // Header area (nav + path + filter + stats)
            VStack(alignment: .leading, spacing: 7) {
                // Row 1: Grouped navigation pill + rounded path bar
                HStack(spacing: 7) {
                    HStack(spacing: 1) {
                        NavIconButton(systemName: "chevron.left", help: "Back", isDisabled: !viewModel.canGoBack) {
                            Task { await viewModel.goBack() }
                        }
                        NavIconButton(systemName: "chevron.right", help: "Forward", isDisabled: !viewModel.canGoForward) {
                            Task { await viewModel.goForward() }
                        }
                        NavIconButton(systemName: "arrow.up", help: "Up", isDisabled: !viewModel.canGoUp) {
                            Task { await viewModel.goUp() }
                        }
                    }
                    .padding(2)
                    .background(
                        RoundedRectangle(cornerRadius: 6)
                            .fill(Color.primary.opacity(0.05))
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 6)
                            .stroke(Color.primary.opacity(0.09), lineWidth: 0.75)
                    )

                    HStack(spacing: 6) {
                        Button {
                            if let picked = pickFolder() {
                                Task { await viewModel.navigate(to: picked) }
                            }
                        } label: {
                            Image(systemName: "folder")
                                .font(.system(size: 11.5))
                                .foregroundStyle(.secondary)
                        }
                        .buttonStyle(.plain)
                        .help("Choose Folder")

                        TextField("Path", text: $pathDraft)
                            .textFieldStyle(.plain)
                            .font(.system(size: 12, design: .monospaced))
                            .focused($pathFocused)
                            .accessibilityIdentifier("pane.\(viewModel.paneLabel).pathField")
                            .onAppear {
                                pathDraft = viewModel.pathText
                            }
                            .onChange(of: viewModel.id) { _, _ in
                                pathDraft = viewModel.pathText
                                suggestionIndex = -1
                            }
                            .onChange(of: viewModel.pathText) { _, newPath in
                                if !pathFocused {
                                    pathDraft = newPath
                                }
                            }
                            .onSubmit {
                                let sug = viewModel.pathSuggestions
                                if suggestionIndex >= 0 && suggestionIndex < sug.count {
                                    applyCompletion(sug[suggestionIndex])
                                } else {
                                    viewModel.clearPathSuggestions()
                                    suggestionIndex = -1
                                    viewModel.pathText = pathDraft
                                    pathFocused = false
                                    Task {
                                        await viewModel.navigateToCurrentPathField()
                                        pathDraft = viewModel.pathText
                                        onRequestTableFocus?()
                                    }
                                }
                            }
                            .onChange(of: pathDraft) { _, newDraft in
                                if pathFocused {
                                    viewModel.computePathSuggestions(for: newDraft)
                                    suggestionIndex = -1
                                }
                            }
                            .onChange(of: pathFocused) { _, focused in
                                if !focused {
                                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
                                        if !pathFocused {
                                            viewModel.clearPathSuggestions()
                                            suggestionIndex = -1
                                            pathDraft = viewModel.pathText
                                        }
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
                                pathDraft = viewModel.pathText
                                pathFocused = false
                                onRequestTableFocus?()
                                return .handled
                            }

                        Button {
                            viewModel.clearPathSuggestions()
                            suggestionIndex = -1
                            viewModel.pathText = pathDraft
                            pathFocused = false
                            Task {
                                await viewModel.navigateToCurrentPathField()
                                pathDraft = viewModel.pathText
                                onRequestTableFocus?()
                            }
                        } label: {
                            Image(systemName: "arrow.right.circle.fill")
                                .font(.system(size: 12))
                                .foregroundStyle(.tertiary)
                        }
                        .buttonStyle(.plain)
                        .help("Go to Path")
                    }
                    .padding(.horizontal, 8)
                    .padding(.vertical, 5)
                    .background(
                        RoundedRectangle(cornerRadius: 6)
                            .fill(Color.primary.opacity(0.04))
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 6)
                            .stroke(pathFocused ? Color.accentColor.opacity(0.6) : Color.primary.opacity(0.10), lineWidth: pathFocused ? 1.25 : 0.75)
                    )
                    .overlay(alignment: .topLeading) {
                        if pathFocused && !viewModel.pathSuggestions.isEmpty {
                            PathCompletionList(
                                suggestions: viewModel.pathSuggestions,
                                selectedIndex: $suggestionIndex,
                                onSelect: { applyCompletion($0) }
                            )
                            .offset(y: 30)
                        }
                    }
                }
                .zIndex(2)

                // Row 2: Quick filter, Search toggle, and tabular summary stats
                HStack(spacing: 8) {
                    HStack(spacing: 5) {
                        Image(systemName: "line.3.horizontal.decrease")
                            .font(.system(size: 10.5))
                            .foregroundStyle(.tertiary)
                        TextField("Quick filter", text: $viewModel.quickFilter)
                            .textFieldStyle(.plain)
                            .font(.system(size: 11.5))
                            .accessibilityIdentifier("pane.\(viewModel.paneLabel).quickFilter")
                        if !viewModel.quickFilter.isEmpty {
                            Button {
                                viewModel.quickFilter = ""
                            } label: {
                                Image(systemName: "xmark.circle.fill")
                                    .font(.system(size: 10.5))
                                    .foregroundStyle(.tertiary)
                            }
                            .buttonStyle(.plain)
                            .help("Clear filter")
                        }
                    }
                    .padding(.horizontal, 7)
                    .padding(.vertical, 3.5)
                    .frame(maxWidth: 190)
                    .background(
                        RoundedRectangle(cornerRadius: 6)
                            .fill(Color.primary.opacity(0.04))
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 6)
                            .stroke(Color.primary.opacity(0.09), lineWidth: 0.75)
                    )

                    Button {
                        showSearch.toggle()
                    } label: {
                        Image(systemName: "magnifyingglass")
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(showSearch ? Color.accentColor : Color.secondary)
                            .frame(width: 24, height: 22)
                            .background(
                                RoundedRectangle(cornerRadius: 6)
                                    .fill(showSearch ? Color.accentColor.opacity(0.14) : Color.primary.opacity(0.04))
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: 6)
                                    .stroke(showSearch ? Color.accentColor.opacity(0.35) : Color.primary.opacity(0.09), lineWidth: 0.75)
                            )
                    }
                    .buttonStyle(.plain)
                    .help("Toggle Search")
                    .accessibilityIdentifier("pane.\(viewModel.paneLabel).searchToggle")

                    Spacer(minLength: 8)

                    Text("\(viewModel.folderCount) folders · \(viewModel.fileCount) files · \(ByteCountFormatter.string(fromByteCount: viewModel.totalFileByteCount, countStyle: .file))")
                        .font(.system(size: 11))
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .zIndex(2)

            if showSearch {
                Divider()
                SearchUIView(paneVM: viewModel) { entries, query in
                    viewModel.feedSearchResults(entries, query: query, baseDirectory: viewModel.currentURL)
                    showSearch = false
                    onRequestTableFocus?()
                }
                .id(viewModel.id)
                .padding(.horizontal, 6)
            }

            if viewModel.isVirtualListing {
                Divider()
                virtualListingBanner
            }

            if let errorMessage = viewModel.errorMessage {
                HStack(spacing: 6) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .font(.caption2)
                    Text(errorMessage)
                        .font(.caption)
                        .lineLimit(2)
                    Spacer()
                }
                .foregroundStyle(.red)
                .padding(.horizontal, 10)
                .padding(.vertical, 4)
                .background(Color.red.opacity(0.08))
            }

            Divider()

            Table(
                viewModel.displayedEntries,
                selection: $viewModel.selectedIDs,
                sortOrder: $viewModel.sortDescriptors,
                columnCustomization: viewModel.paneLabel == "right" ? $columnsStore.rightCustomization : $columnsStore.leftCustomization
            ) {
                TableColumn("Drag") { entry in
                    if entry.isParentNavigation || viewModel.isInsideArchive {
                        Color.clear
                    } else {
                        Image(systemName: "line.3.horizontal")
                            .font(.system(size: 10))
                            .foregroundStyle(.quaternary)
                            .help("Drag")
                            .onDrag {
                                NSItemProvider(object: entry.url as NSURL)
                            }
                    }
                }
                .width(min: 36, ideal: 40, max: 44)
                .customizationID(TableColumnsStore.ColumnID.drag.rawValue)

                TableColumn("Name", value: \.name) { entry in
                    NameColumnCell(
                        viewModel: viewModel,
                        entry: entry,
                        fileIconStyleRaw: fileIconStyleRaw,
                        icon: iconInfo(for: entry),
                        accessibilityLabel: accessibilityLabel(for: entry),
                        onFinishRename: { onRequestTableFocus?() }
                    )
                }
                .width(min: 180, ideal: 320)
                .customizationID(TableColumnsStore.ColumnID.name.rawValue)
                .disabledCustomizationBehavior(.visibility)

                TableColumn("Kind", value: \.kindText) { entry in
                    Text(entry.kindText)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                .width(min: 96, ideal: 130)
                .customizationID(TableColumnsStore.ColumnID.kind.rawValue)

                TableColumn("Size", value: \.effectiveSize) { entry in
                    Text(entry.sizeText)
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, alignment: .trailing)
                }
                .width(min: 84, ideal: 110)
                .customizationID(TableColumnsStore.ColumnID.size.rawValue)

                TableColumn("Modified", value: \.sortableModificationDate) { entry in
                    Text(entry.modifiedText)
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                .width(min: 128, ideal: 160)
                .customizationID(TableColumnsStore.ColumnID.modified.rawValue)

                TableColumn("Git") { entry in
                    GitStatusBadge(entry: entry)
                        .accessibilityLabel(entry.gitStatusText.isEmpty ? "No Git changes" : "Git: \(entry.gitStatusText)")
                }
                .width(min: 68, ideal: 100, max: 130)
                .customizationID(TableColumnsStore.ColumnID.git.rawValue)

                TableColumn("Created", value: \.sortableCreationDate) { entry in
                    Text(entry.createdText)
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                .width(min: 128, ideal: 160)
                .customizationID(TableColumnsStore.ColumnID.created.rawValue)
                .defaultVisibility(.hidden)

                TableColumn("Extension", value: \.extensionText) { entry in
                    Text(entry.extensionText.isEmpty ? "--" : entry.extensionText)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                .width(min: 64, ideal: 84)
                .customizationID(TableColumnsStore.ColumnID.ext.rawValue)
                .defaultVisibility(.hidden)

                TableColumn("Permissions", value: \.permissionsText) { entry in
                    Text(entry.permissionsText)
                        .font(.system(.body, design: .monospaced))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                .width(min: 88, ideal: 104)
                .customizationID(TableColumnsStore.ColumnID.permissions.rawValue)
                .defaultVisibility(.hidden)

                TableColumn("Tags", value: \.tagsText) { entry in
                    if entry.tags.isEmpty {
                        Text("--")
                            .foregroundStyle(.tertiary)
                    } else {
                        HStack(spacing: 5) {
                            TagDotsView(tags: entry.tags)
                            Text(entry.tagsText)
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                        }
                    }
                }
                .width(min: 80, ideal: 120)
                .customizationID(TableColumnsStore.ColumnID.tags.rawValue)
                .defaultVisibility(.hidden)
            }
            .contextMenu(forSelectionType: String.self) { selectedIDs in
                rowContextMenu(for: selectedIDs)
            }
            .accessibilityIdentifier("pane.\(viewModel.paneLabel).table")
            .background(
                PaneTableFocusAnchor(
                    isActive: isActive,
                    isRenaming: viewModel.renamingID != nil,
                    focusToken: focusToken,
                    tableViewBox: tableViewBox
                )
            )
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .onDrop(of: ["public.file-url"], isTargeted: nil, perform: onDropProviders)
            .onChange(of: viewModel.sortDescriptors) { _, _ in
                viewModel.saveSortState()
            }
            .onChange(of: viewModel.selectedIDs) { _, newValue in
                guard let selectedID = newValue.first else {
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
            }

            Divider()

            // Compact pane footer
            HStack(spacing: 8) {
                if showSelectedSummary && !selectedNamesSummary.isEmpty {
                    Text("Selected: \(selectedNamesSummary)")
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                } else {
                    Text(viewModel.currentURL.path)
                        .font(.system(size: 11))
                        .foregroundStyle(.tertiary)
                        .lineLimit(1)
                        .truncationMode(.head)
                        .onTapGesture {
                            onActivate()
                        }
                }
                Spacer(minLength: 8)
                Text("\(viewModel.displayedItemCount)/\(viewModel.entries.count) items · \(viewModel.selectedRealCount) selected · \(ByteCountFormatter.string(fromByteCount: viewModel.selectedByteCount, countStyle: .file))")
                    .font(.system(size: 11))
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .accessibilityIdentifier("pane.\(viewModel.paneLabel).footerSummary")
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(Color(NSColor.windowBackgroundColor).opacity(0.45))
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("\(title.isEmpty ? "File" : title) pane\(isActive ? ", active" : "")")
        .accessibilityHint("\(viewModel.folderCount) folders, \(viewModel.fileCount) files at \(viewModel.currentURL.lastPathComponent)")
    }

    // MARK: - Virtual listing banner (Search Feed / Branch View)

    @ViewBuilder
    private var virtualListingBanner: some View {
        HStack(spacing: 8) {
            switch viewModel.virtualMode {
            case .none:
                EmptyView()
            case .searchResults(let query, _):
                Image(systemName: "magnifyingglass")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(Color.accentColor)
                Text("Search: \"\(query)\" · \(viewModel.entries.count) item\(viewModel.entries.count == 1 ? "" : "s")")
                    .font(.caption.weight(.medium))
                    .lineLimit(1)
            case .branchView(_, let truncated):
                Image(systemName: "arrow.triangle.branch")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(Color.accentColor)
                Text("Branch View · \(viewModel.entries.count) file\(viewModel.entries.count == 1 ? "" : "s")\(truncated ? " (capped at 5,000)" : "")")
                    .font(.caption.weight(.medium))
                    .lineLimit(1)
            }
            Spacer()
            Button("Exit") {
                Task {
                    await viewModel.exitVirtualListing()
                    onRequestTableFocus?()
                }
            }
            .buttonStyle(.bordered)
            .controlSize(.mini)
            .accessibilityIdentifier("pane.\(viewModel.paneLabel).exitVirtual")
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .background(Color.accentColor.opacity(0.09))
    }

    private func beginContextMenuRename(_ entry: FileEntry) {
        onActivate()
        viewModel.selectedIDs = [entry.id]
        DispatchQueue.main.async {
            viewModel.startInlineRename(entry)
        }
    }

    // MARK: - Context menu (full-row, single & multi-selection)

    @ViewBuilder
    private func rowContextMenu(for selectedIDs: Set<String>) -> some View {
        let matched = viewModel.displayedEntries.filter { selectedIDs.contains($0.id) }
        let realEntries = matched.filter { !$0.isParentNavigation }

        if realEntries.isEmpty && matched.contains(where: \.isParentNavigation) {
            Button {
                Task { await viewModel.goUp() }
            } label: {
                Label("Open Parent Folder", systemImage: "arrow.turn.left.up")
            }
        } else if viewModel.isInsideArchive, let archiveURL = viewModel.archiveURL {
            let archiveItems = viewModel.archiveEntries(for: Set(realEntries.map(\.id)))
            Button {
                onExtractToOtherPane?(archiveURL, archiveItems)
            } label: {
                Label("Extract to Other Pane", systemImage: "arrow.up.bin")
            }
            Button {
                onExtractHere?(archiveURL, archiveItems)
            } label: {
                Label("Extract Here", systemImage: "archivebox")
            }
            if viewModel.isInsideWritableZip {
                Divider()
                if realEntries.count == 1, let single = realEntries.first {
                    Button {
                        beginContextMenuRename(single)
                    } label: {
                        Label("Rename", systemImage: "pencil")
                    }
                }
                Button(role: .destructive) {
                    Task { await viewModel.removeFromOpenArchive(realEntries) }
                } label: {
                    Label("Remove from Archive", systemImage: "trash")
                }
            }
        } else if realEntries.count == 1, let entry = realEntries.first {
            if entry.isDirectory {
                Button {
                    open(entry)
                } label: {
                    Label("Open Folder", systemImage: "folder")
                }
                Button {
                    FavoritesStore.shared.add(path: entry.url.path)
                } label: {
                    Label("Add to Favorites", systemImage: "star")
                }
            } else if viewModel.isArchive(entry) {
                Button {
                    open(entry)
                } label: {
                    Label("Browse Archive", systemImage: "archivebox")
                }
                Button {
                    onExtractToOtherPane?(entry.url, [])
                } label: {
                    Label("Extract to Other Pane", systemImage: "arrow.up.bin")
                }
                Button {
                    onExtractHere?(entry.url, [])
                } label: {
                    Label("Extract Here", systemImage: "tray.and.arrow.down")
                }
                Button {
                    quickLook(entry)
                } label: {
                    Label("Quick Look", systemImage: "eye")
                }
            } else {
                Button {
                    open(entry)
                } label: {
                    Label("Open", systemImage: "arrow.up.forward.app")
                }
                Button {
                    quickLook(entry)
                } label: {
                    Label("Quick Look", systemImage: "eye")
                }
                Button {
                    onViewFile?(entry)
                } label: {
                    Label("Inspect (Text / Hex)", systemImage: "doc.text.magnifyingglass")
                }
            }

            Button {
                onGetInfo?(entry)
            } label: {
                Label("Get Info", systemImage: "info.circle")
            }

            if entry.isDirectory {
                Button {
                    onCalculateFolderSizes?([entry])
                } label: {
                    Label("Calculate Folder Size", systemImage: "sum")
                }
            }

            Button {
                NSWorkspace.shared.activateFileViewerSelecting([entry.url])
            } label: {
                Label("Open in Finder", systemImage: "magnifyingglass")
            }

            Menu("Tags") {
                ForEach(FinderTagColor.allCases, id: \.rawValue) { tag in
                    Button {
                        Task { await viewModel.toggleTag(tag.rawValue, on: [entry]) }
                    } label: {
                        Label(
                            tag.rawValue,
                            systemImage: entry.tags.contains(tag.rawValue) ? "checkmark.circle.fill" : "circle.fill"
                        )
                    }
                }
                if !entry.tags.isEmpty {
                    Divider()
                    Button("Clear Tags") {
                        Task { await viewModel.clearTags(on: [entry]) }
                    }
                }
            }

            Divider()

            Button {
                let pasteboard = NSPasteboard.general
                pasteboard.clearContents()
                pasteboard.writeObjects([entry.url as NSURL])
            } label: {
                Label("Copy", systemImage: "doc.on.doc")
            }

            Button {
                Task { await viewModel.duplicate(entry) }
            } label: {
                Label("Duplicate", systemImage: "plus.square.on.square")
            }

            Button {
                Task { await viewModel.compress(entry) }
            } label: {
                Label("Compress \"\(entry.name)\"", systemImage: "archivebox")
            }

            if !entry.isDirectory {
                Button {
                    onSplitCombine?(entry)
                } label: {
                    Label("Split / Combine…", systemImage: "scissors")
                }
            }

            Divider()

            Button {
                beginContextMenuRename(entry)
            } label: {
                Label("Rename", systemImage: "pencil")
            }

            Button {
                moveToTrash([entry])
            } label: {
                Label("Move to Trash", systemImage: "trash")
            }

            Button(role: .destructive) {
                deletePermanently([entry])
            } label: {
                Label("Delete Permanently…", systemImage: "trash.slash")
            }

            Divider()

            Button {
                let pasteboard = NSPasteboard.general
                pasteboard.clearContents()
                pasteboard.setString(entry.url.path, forType: .string)
            } label: {
                Label("Copy Path", systemImage: "link")
            }
        } else if realEntries.count > 1 {
            Button {
                onBatchRename?(realEntries.map(\.url))
            } label: {
                Label("Batch Rename…", systemImage: "pencil.line")
            }

            let dirs = realEntries.filter(\.isDirectory)
            if !dirs.isEmpty {
                Button {
                    onCalculateFolderSizes?(dirs)
                } label: {
                    Label("Calculate Folder Sizes", systemImage: "sum")
                }
            }

            Menu("Tags") {
                ForEach(FinderTagColor.allCases, id: \.rawValue) { tag in
                    let allTagged = realEntries.allSatisfy { $0.tags.contains(tag.rawValue) }
                    Button {
                        Task { await viewModel.toggleTag(tag.rawValue, on: realEntries) }
                    } label: {
                        Label(
                            tag.rawValue,
                            systemImage: allTagged ? "checkmark.circle.fill" : "circle.fill"
                        )
                    }
                }
                Divider()
                Button("Clear Tags") {
                    Task { await viewModel.clearTags(on: realEntries) }
                }
            }

            Button {
                moveToTrash(realEntries)
            } label: {
                Label("Move \(realEntries.count) Items to Trash", systemImage: "trash")
            }

            Button(role: .destructive) {
                deletePermanently(realEntries)
            } label: {
                Label("Delete \(realEntries.count) Items Permanently…", systemImage: "trash.slash")
            }

            Divider()

            Button {
                let pasteboard = NSPasteboard.general
                pasteboard.clearContents()
                pasteboard.setString(realEntries.map(\.url.path).joined(separator: "\n"), forType: .string)
            } label: {
                Label("Copy \(realEntries.count) Paths", systemImage: "link")
            }
        }
    }

    // MARK: - File-type iconography

    private func iconInfo(for entry: FileEntry) -> (symbol: String, color: Color) {
        if entry.isParentNavigation {
            return ("arrow.turn.left.up", .accentColor)
        }
        if entry.isDirectory {
            return ("folder.fill", Color(nsColor: .systemBlue))
        }
        switch entry.url.pathExtension.lowercased() {
        case "zip", "tar", "gz", "bz2", "xz", "7z", "rar":
            return ("doc.zipper", .indigo)
        case "png", "jpg", "jpeg", "gif", "webp", "heic", "svg", "icns", "tiff", "bmp":
            return ("photo", .teal)
        case "mp4", "mov", "mkv", "avi", "webm":
            return ("film", .pink)
        case "mp3", "wav", "m4a", "flac", "aac", "ogg":
            return ("music.note", .orange)
        case "pdf":
            return ("doc.richtext", .red)
        case "swift", "py", "js", "ts", "tsx", "jsx", "rs", "go", "c", "cpp", "h",
             "java", "kt", "rb", "sh", "zsh", "json", "yaml", "yml", "toml", "xml",
             "html", "css":
            return ("chevron.left.forwardslash.chevron.right", .mint)
        case "md", "txt", "rtf", "log", "csv":
            return ("doc.text", .secondary)
        default:
            return ("doc", .secondary)
        }
    }

    // MARK: - Actions & helpers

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

    private var selectedNamesSummary: String {
        let names = viewModel.displayedEntries
            .filter { !$0.isParentNavigation && viewModel.selectedIDs.contains($0.id) }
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
        if entry.isParentNavigation {
            Task { await viewModel.goUp() }
            return
        }
        if entry.isDirectory || viewModel.isArchive(entry) {
            Task { await viewModel.navigate(to: entry.url) }
            return
        }
        NSWorkspace.shared.open(entry.url)
    }

    private func quickLook(_ entry: FileEntry) {
        if let onQuickLook {
            onQuickLook(entry)
        } else {
            QuickLookController.shared.toggle(urls: [entry.url])
        }
    }

    private func moveToTrash(_ entries: [FileEntry]) {
        guard !entries.isEmpty else { return }
        if confirmMoveToTrash {
            let alert = NSAlert()
            if entries.count == 1, let single = entries.first {
                alert.messageText = String(localized: "Move \"\(single.name)\" to Trash?")
            } else {
                alert.messageText = String(localized: "Move \(entries.count) items to Trash?")
            }
            alert.informativeText = String(localized: "You can restore them later from Trash.")
            alert.alertStyle = .warning
            alert.addButton(withTitle: String(localized: "Move to Trash"))
            alert.addButton(withTitle: String(localized: "Cancel"))

            guard alert.runModal() == .alertFirstButtonReturn else { return }
        }

        Task { await viewModel.moveToTrash(entries) }
    }

    private func deletePermanently(_ entries: [FileEntry]) {
        guard !entries.isEmpty else { return }
        let alert = NSAlert()
        if entries.count == 1, let single = entries.first {
            alert.messageText = String(localized: "Delete \"\(single.name)\" permanently?")
        } else {
            alert.messageText = String(localized: "Delete \(entries.count) items permanently?")
        }
        alert.informativeText = String(localized: "This cannot be undone. Items will bypass the Trash and be removed immediately.")
        alert.alertStyle = .critical
        alert.addButton(withTitle: String(localized: "Delete"))
        alert.addButton(withTitle: String(localized: "Cancel"))

        guard alert.runModal() == .alertFirstButtonReturn else { return }
        Task { await viewModel.deletePermanently(entries) }
    }

    private func applyCompletion(_ chosen: String) {
        pathDraft = chosen
        suggestionIndex = -1
        if chosen.hasSuffix("/") {
            viewModel.computePathSuggestions(for: chosen)
        } else {
            viewModel.clearPathSuggestions()
            viewModel.pathText = chosen
            pathFocused = false
            Task {
                await viewModel.navigateToCurrentPathField()
                pathDraft = viewModel.pathText
                onRequestTableFocus?()
            }
        }
    }
}

// MARK: - AppKit first-responder handoff for pane Table

private struct PaneTableFocusAnchor: NSViewRepresentable {
    let isActive: Bool
    let isRenaming: Bool
    let focusToken: Int
    let tableViewBox: WeakViewBox?

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeNSView(context: Context) -> NSView {
        let view = NSView(frame: .zero)
        view.translatesAutoresizingMaskIntoConstraints = false
        return view
    }

    func updateNSView(_ nsView: NSView, context: Context) {
        if isRenaming {
            context.coordinator.lastAppliedToken = focusToken
            return
        }
        let shouldFocus = isActive && context.coordinator.lastAppliedToken != focusToken
        if shouldFocus {
            context.coordinator.lastAppliedToken = focusToken
        }
        let needsTableRef = tableViewBox?.view == nil
        guard shouldFocus || needsTableRef else { return }
        DispatchQueue.main.async {
            guard !isRenaming,
                  let window = nsView.window,
                  let contentView = window.contentView else { return }
            let anchorRect = nsView.convert(nsView.bounds, to: nil)
            let center = NSPoint(x: anchorRect.midX, y: anchorRect.midY)
            guard let table = findTableView(in: contentView, containingWindowPoint: center) else { return }
            tableViewBox?.view = table
            if shouldFocus && window.firstResponder !== table {
                window.makeFirstResponder(table)
            }
        }
    }

    @MainActor
    private func findTableView(in root: NSView, containingWindowPoint point: NSPoint) -> NSTableView? {
        if let table = root as? NSTableView {
            let container = table.enclosingScrollView ?? table
            let frameInWindow = container.convert(container.bounds, to: nil)
            if frameInWindow.contains(point) {
                return table
            }
        }
        for subview in root.subviews {
            if let match = findTableView(in: subview, containingWindowPoint: point) {
                return match
            }
        }
        return nil
    }

    final class Coordinator {
        var lastAppliedToken: Int = -1
    }
}

// MARK: - Navigation icon button

private struct NavIconButton: View {
    let systemName: String
    let help: String
    let isDisabled: Bool
    let action: () -> Void

    @State private var isHovered = false

    var body: some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(isDisabled ? .quaternary : (isHovered ? .primary : .secondary))
                .frame(width: 24, height: 22)
                .background(
                    RoundedRectangle(cornerRadius: 4)
                        .fill(isHovered && !isDisabled ? Color.primary.opacity(0.08) : Color.clear)
                )
        }
        .buttonStyle(.plain)
        .disabled(isDisabled)
        .help(help)
        .onHover { isHovered = $0 }
    }
}

// MARK: - Name column cell (observes PaneViewModel directly to bypass Table cell caching)

private struct NameColumnCell: View {
    @ObservedObject var viewModel: PaneViewModel
    let entry: FileEntry
    let fileIconStyleRaw: String
    let icon: (symbol: String, color: Color)
    let accessibilityLabel: String
    let onFinishRename: () -> Void

    var body: some View {
        if entry.isParentNavigation {
            HStack(spacing: 6) {
                Image(systemName: icon.symbol)
                    .foregroundStyle(icon.color)
                    .font(.system(size: 12, weight: .semibold))
                    .frame(width: 16, alignment: .center)
                Text(entry.name)
                    .fontWeight(.medium)
                    .lineLimit(1)
            }
            .accessibilityElement(children: .combine)
            .accessibilityLabel("Parent folder")
            .accessibilityHint("Double-tap or press Return to go up one folder.")
        } else if entry.id == viewModel.renamingID {
            let style = FileIconStyle(rawValue: fileIconStyleRaw) ?? .sfSymbols
            HStack(spacing: 6) {
                if viewModel.isInsideArchive || style == .sfSymbols {
                    Image(systemName: icon.symbol)
                        .foregroundStyle(icon.color)
                        .font(.system(size: 12.5))
                        .frame(width: 16, alignment: .center)
                } else {
                    FileRowIconView(
                        url: entry.url,
                        modificationDate: entry.modificationDate,
                        useThumbnail: style == .thumbnails
                    )
                }
                InlineRenameTextField(
                    viewModel: viewModel,
                    isDirectory: entry.isDirectory,
                    onFinish: onFinishRename
                )
                .frame(maxWidth: .infinity, minHeight: 20, maxHeight: 22, alignment: .leading)
            }
        } else {
            let style = FileIconStyle(rawValue: fileIconStyleRaw) ?? .sfSymbols
            HStack(spacing: 6) {
                if viewModel.isInsideArchive || style == .sfSymbols {
                    Image(systemName: icon.symbol)
                        .foregroundStyle(icon.color)
                        .font(.system(size: 12.5))
                        .frame(width: 16, alignment: .center)
                } else {
                    FileRowIconView(
                        url: entry.url,
                        modificationDate: entry.modificationDate,
                        useThumbnail: style == .thumbnails
                    )
                }
                Text(entry.name)
                    .lineLimit(1)
                if let rel = viewModel.relativeSubpath(for: entry) {
                    Text(rel)
                        .font(.caption2)
                        .foregroundStyle(.tertiary)
                        .lineLimit(1)
                        .truncationMode(.head)
                }
                if !entry.tags.isEmpty {
                    TagDotsView(tags: entry.tags)
                }
            }
            .accessibilityElement(children: .combine)
            .accessibilityLabel(accessibilityLabel)
            .accessibilityHint(entry.isDirectory ? "Folder. Double-tap to open." : "File. Double-tap to open.")
        }
    }
}

// MARK: - Inline rename field (AppKit NSTextField for reliable NSTableView editing)

private struct InlineRenameTextField: NSViewRepresentable {
    @ObservedObject var viewModel: PaneViewModel
    let isDirectory: Bool
    var onFinish: () -> Void = {}

    func makeCoordinator() -> Coordinator {
        Coordinator(viewModel: viewModel, isDirectory: isDirectory, onFinish: onFinish)
    }

    func makeNSView(context: Context) -> NSTextField {
        let field = NSTextField(string: viewModel.renameText)
        field.isEditable = true
        field.isSelectable = true
        field.isBordered = true
        field.bezelStyle = .roundedBezel
        field.drawsBackground = true
        field.usesSingleLineMode = true
        field.lineBreakMode = .byTruncatingMiddle
        field.font = .systemFont(ofSize: NSFont.systemFontSize)
        field.controlSize = .small
        field.setContentHuggingPriority(.defaultLow, for: .horizontal)
        field.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        field.setAccessibilityIdentifier("pane.\(viewModel.paneLabel).inlineRenameField")
        field.delegate = context.coordinator
        context.coordinator.textField = field

        DispatchQueue.main.async {
            context.coordinator.focusField(retryRemaining: 4)
        }
        return field
    }

    func updateNSView(_ nsView: NSTextField, context: Context) {
        context.coordinator.viewModel = viewModel
        context.coordinator.isDirectory = isDirectory
        context.coordinator.onFinish = onFinish
        context.coordinator.textField = nsView
        if nsView.stringValue != viewModel.renameText && nsView.currentEditor() == nil {
            nsView.stringValue = viewModel.renameText
        }
        if !context.coordinator.hasAcquiredFocus && !context.coordinator.didFinish && !context.coordinator.isDismantled {
            DispatchQueue.main.async {
                context.coordinator.focusField(retryRemaining: 4)
            }
        }
    }

    static func dismantleNSView(_ nsView: NSTextField, coordinator: Coordinator) {
        coordinator.isDismantled = true
    }

    @MainActor
    final class Coordinator: NSObject, NSTextFieldDelegate {
        var viewModel: PaneViewModel
        var isDirectory: Bool
        var onFinish: () -> Void
        weak var textField: NSTextField?
        var hasAcquiredFocus = false
        var didFinish = false
        var isDismantled = false

        init(viewModel: PaneViewModel, isDirectory: Bool, onFinish: @escaping () -> Void) {
            self.viewModel = viewModel
            self.isDirectory = isDirectory
            self.onFinish = onFinish
        }

        func focusField(retryRemaining: Int) {
            guard !isDismantled, !didFinish, !hasAcquiredFocus,
                  let field = textField else { return }
            guard let window = field.window else {
                if retryRemaining > 0 {
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) { [weak self] in
                        self?.focusField(retryRemaining: retryRemaining - 1)
                    }
                }
                return
            }

            window.makeFirstResponder(field)
            if let editor = field.currentEditor() {
                hasAcquiredFocus = true
                let text = field.stringValue as NSString
                if !isDirectory {
                    let dotRange = text.range(of: ".", options: .backwards)
                    if dotRange.location != NSNotFound && dotRange.location > 0 {
                        editor.selectedRange = NSRange(location: 0, length: dotRange.location)
                    } else {
                        editor.selectedRange = NSRange(location: 0, length: text.length)
                    }
                } else {
                    editor.selectedRange = NSRange(location: 0, length: text.length)
                }
            } else if retryRemaining > 0 {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) { [weak self] in
                    self?.focusField(retryRemaining: retryRemaining - 1)
                }
            }
        }

        nonisolated func controlTextDidChange(_ obj: Notification) {
            MainActor.assumeIsolated {
                guard let field = textField else { return }
                viewModel.renameText = field.stringValue
            }
        }

        nonisolated func control(_ control: NSControl, textView: NSTextView, doCommandBy commandSelector: Selector) -> Bool {
            MainActor.assumeIsolated {
                if commandSelector == #selector(NSResponder.insertNewline(_:)) {
                    didFinish = true
                    if let field = textField {
                        viewModel.renameText = field.stringValue
                    }
                    let vm = viewModel
                    let finish = onFinish
                    Task { @MainActor in
                        await vm.commitInlineRename()
                        finish()
                    }
                    return true
                }
                if commandSelector == #selector(NSResponder.cancelOperation(_:)) {
                    didFinish = true
                    viewModel.cancelInlineRename()
                    onFinish()
                    return true
                }
                return false
            }
        }

        nonisolated func controlTextDidEndEditing(_ obj: Notification) {
            MainActor.assumeIsolated {
                guard hasAcquiredFocus, !didFinish, !isDismantled else { return }
                didFinish = true
                viewModel.cancelInlineRename()
                onFinish()
            }
        }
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
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                ForEach(0 ..< capped.count, id: \.self) { idx in
                    CompletionRow(path: capped[idx], isSelected: idx == selectedIndex)
                        .onTapGesture { onSelect(capped[idx]) }
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: 200, alignment: .topLeading)
        .background(bgColor)
        .clipShape(RoundedRectangle(cornerRadius: 6))
        .overlay(RoundedRectangle(cornerRadius: 6).stroke(borderColor, lineWidth: 1))
        .shadow(color: .black.opacity(0.35), radius: 8, y: 4)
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

// MARK: - Finder Tags helpers

enum FinderTagColor: String, CaseIterable {
    case red = "Red"
    case orange = "Orange"
    case yellow = "Yellow"
    case green = "Green"
    case blue = "Blue"
    case purple = "Purple"
    case gray = "Gray"

    var color: Color {
        switch self {
        case .red:    return .red
        case .orange: return .orange
        case .yellow: return .yellow
        case .green:  return .green
        case .blue:   return .blue
        case .purple: return .purple
        case .gray:   return .gray
        }
    }

    static func color(forTagName name: String) -> Color {
        FinderTagColor(rawValue: name)?.color ?? .secondary
    }
}

private struct TagDotsView: View {
    let tags: [String]

    var body: some View {
        HStack(spacing: 3) {
            ForEach(Array(tags.prefix(3)), id: \.self) { tag in
                Circle()
                    .fill(FinderTagColor.color(forTagName: tag))
                    .frame(width: 6.5, height: 6.5)
                    .accessibilityLabel(tag)
            }
        }
    }
}
