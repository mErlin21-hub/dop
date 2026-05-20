import SwiftUI
import AppKit

struct FileListPaneView: View {
    private enum SortColumn: String, CaseIterable {
        case name = "Name"
        case kind = "Kind"
        case size = "Size"
        case modified = "Modified"
    }

    let title: String
    @ObservedObject var viewModel: PaneViewModel
    let isActive: Bool
    let onActivate: () -> Void
    let onDropProviders: ([NSItemProvider]) -> Bool

    @State private var quickFilter: String = ""
    @State private var sortColumn: SortColumn = .name
    @State private var sortAscending: Bool = true
    @State private var lastSelectedID: String?
    @State private var lastClickID: String?
    @State private var lastClickTimestamp: TimeInterval = 0

    @AppStorage("settings.showSelectedSummary") private var showSelectedSummary = true
    @AppStorage("settings.confirmMoveToTrash") private var confirmMoveToTrash = true

    private var displayedEntries: [FileEntry] {
        let filtered: [FileEntry]
        if quickFilter.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            filtered = viewModel.entries
        } else {
            filtered = viewModel.entries.filter {
                $0.name.localizedCaseInsensitiveContains(quickFilter) ||
                $0.kindText.localizedCaseInsensitiveContains(quickFilter)
            }
        }

        return filtered.sorted { lhs, rhs in
            let result: Bool
            switch sortColumn {
            case .name:
                result = lhs.name.localizedCaseInsensitiveCompare(rhs.name) == .orderedAscending
            case .kind:
                result = lhs.kindText.localizedCaseInsensitiveCompare(rhs.kindText) == .orderedAscending
            case .size:
                result = lhs.size < rhs.size
            case .modified:
                result = (lhs.modificationDate ?? .distantPast) < (rhs.modificationDate ?? .distantPast)
            }
            return sortAscending ? result : !result
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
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

                Button("Load") {
                    Task { await viewModel.navigateToCurrentPathField() }
                }
                .keyboardShortcut(.return, modifiers: [.command])
            }

            HStack(spacing: 8) {
                TextField("Quick filter", text: $quickFilter)
                    .textFieldStyle(.roundedBorder)

                Picker("Sort", selection: $sortColumn) {
                    ForEach(SortColumn.allCases, id: \.self) { column in
                        Text(column.rawValue).tag(column)
                    }
                }
                .pickerStyle(.menu)
                .frame(width: 110)

                Button {
                    sortAscending.toggle()
                } label: {
                    Image(systemName: sortAscending ? "arrow.up" : "arrow.down")
                }
                .help(sortAscending ? "Ascending" : "Descending")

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

            if let errorMessage = viewModel.errorMessage {
                Text(errorMessage)
                    .font(.caption)
                    .foregroundStyle(.red)
            }

            Table(displayedEntries, selection: $viewModel.selectedIDs) {
                TableColumn("") { entry in
                    Image(systemName: "line.3.horizontal")
                        .foregroundStyle(.tertiary)
                        .help("Drag")
                        .onDrag {
                            NSItemProvider(object: entry.url as NSURL)
                        }
                }
                .width(min: 20, ideal: 24, max: 28)

                TableColumn("Name") { entry in
                    let row = HStack(spacing: 6) {
                        Image(systemName: entry.isDirectory ? "folder.fill" : "doc")
                            .foregroundStyle(entry.isDirectory ? .yellow : .secondary)
                        Text(entry.name)
                            .lineLimit(1)
                    }
                    .contextMenu {
                        if entry.isDirectory {
                            Button("Open Folder") {
                                open(entry)
                            }
                        } else {
                            Button("Open") {
                                open(entry)
                            }

                            Button("Quick Look") {
                                quickLook(entry)
                            }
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

                        Button("Rename…") {
                            promptRename(entry)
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

                    if entry.isDirectory {
                        row.simultaneousGesture(TapGesture(count: 1).onEnded {
                            handleDirectoryClick(entry)
                        })
                    } else {
                        row
                    }
                }
                .width(min: 180, ideal: 320)

                TableColumn("Kind") { entry in
                    Text(entry.kindText)
                        .foregroundStyle(.secondary)
                }
                .width(min: 100, ideal: 140)

                TableColumn("Size") { entry in
                    Text(entry.sizeText)
                        .foregroundStyle(.secondary)
                }
                .width(min: 90, ideal: 120)

                TableColumn("Modified") { entry in
                    Text(entry.modifiedText)
                        .foregroundStyle(.secondary)
                }
                .width(min: 130, ideal: 170)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .onDrop(of: ["public.file-url"], isTargeted: nil, perform: onDropProviders)
            .onChange(of: viewModel.selectedIDs) { _, newValue in
                guard let selectedID = newValue.first else {
                    lastSelectedID = nil
                    return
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
                Text("\(displayedEntries.count)/\(viewModel.entries.count) items | \(viewModel.selectedIDs.count) selected | \(ByteCountFormatter.string(fromByteCount: viewModel.selectedByteCount, countStyle: .file))")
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

    private var selectedDirectoryEntry: FileEntry? {
        guard let id = viewModel.selectedIDs.first,
              let entry = displayedEntries.first(where: { $0.id == id }),
              entry.isDirectory else {
            return nil
        }
        return entry
    }

    private var selectedNamesSummary: String {
        let names = displayedEntries
            .filter { viewModel.selectedIDs.contains($0.id) }
            .map(\.name)

        guard !names.isEmpty else { return "" }
        if names.count <= 3 {
            return names.joined(separator: ", ")
        }
        return names.prefix(3).joined(separator: ", ") + " +\(names.count - 3) more"
    }

    private func handleDirectoryClick(_ entry: FileEntry) {
        let now = ProcessInfo.processInfo.systemUptime
        let clickInterval = now - lastClickTimestamp
        let isDoubleClick = lastClickID == entry.id && clickInterval <= NSEvent.doubleClickInterval

        lastClickID = entry.id
        lastClickTimestamp = now

        guard isDoubleClick else { return }

        Task {
            await DebugEventLogger.shared.log(
                category: "pane",
                action: "double-click-open",
                payload: [
                    "path": entry.url.path,
                    "name": entry.name,
                    "interval": String(format: "%.3f", clickInterval)
                ]
            )
            await viewModel.openEntryIfDirectory(entry)
        }
    }

    private func open(_ entry: FileEntry) {
        if entry.isDirectory {
            Task { await viewModel.openEntryIfDirectory(entry) }
            return
        }
        NSWorkspace.shared.open(entry.url)
    }

    private func quickLook(_ entry: FileEntry) {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/qlmanage")
        process.arguments = ["-p", entry.url.path]
        process.standardOutput = nil
        process.standardError = nil
        try? process.run()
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
}
