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

    @State private var quickFilter: String = ""
    @State private var sortColumn: SortColumn = .name
    @State private var sortAscending: Bool = true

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
                TableColumn("Name") { entry in
                    HStack(spacing: 6) {
                        Image(systemName: entry.isDirectory ? "folder.fill" : "doc")
                            .foregroundStyle(entry.isDirectory ? .yellow : .secondary)
                        Text(entry.name)
                            .lineLimit(1)
                    }
                    .contentShape(Rectangle())
                    .onTapGesture(count: 2) {
                        Task { await viewModel.openEntryIfDirectory(entry) }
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
            .onTapGesture {
                onActivate()
            }

            HStack {
                Text(viewModel.currentURL.path)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                Spacer()
                Text("\(displayedEntries.count)/\(viewModel.entries.count) items | \(viewModel.selectedIDs.count) selected | \(ByteCountFormatter.string(fromByteCount: viewModel.selectedByteCount, countStyle: .file))")
                    .font(.caption)
                    .foregroundStyle(.secondary)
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
        .contentShape(Rectangle())
        .onTapGesture {
            onActivate()
        }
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
}
