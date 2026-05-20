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

            List(viewModel.entries, selection: $viewModel.selectedIDs) { entry in
                HStack {
                    Image(systemName: entry.isDirectory ? "folder" : "doc")
                        .foregroundStyle(entry.isDirectory ? .yellow : .secondary)
                    Text(entry.name)
                    Spacer()
                    if !entry.isDirectory {
                        Text(ByteCountFormatter.string(fromByteCount: entry.size, countStyle: .file))
                            .foregroundStyle(.secondary)
                    }
                }
                .contentShape(Rectangle())
                .onTapGesture(count: 2) {
                    Task { await viewModel.openEntryIfDirectory(entry) }
                }
            }
            .frame(minHeight: 360)

            HStack {
                Text("\(viewModel.entries.count) items")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Spacer()
                Text("\(viewModel.selectedIDs.count) selected")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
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
