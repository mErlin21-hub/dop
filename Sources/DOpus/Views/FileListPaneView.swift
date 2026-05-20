import SwiftUI
import AppKit

struct FileListPaneView: View {
    let title: String
    @ObservedObject var viewModel: PaneViewModel

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(.headline)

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

            if let errorMessage = viewModel.errorMessage {
                Text(errorMessage)
                    .font(.caption)
                    .foregroundStyle(.red)
            }

            Table(viewModel.entries, selection: $viewModel.selectedIDs) {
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

            HStack {
                Text(viewModel.currentURL.path)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                Spacer()
                Text("\(viewModel.entries.count) items | \(viewModel.selectedIDs.count) selected | \(ByteCountFormatter.string(fromByteCount: viewModel.selectedByteCount, countStyle: .file))")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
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
