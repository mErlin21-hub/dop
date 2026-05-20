import SwiftUI

struct FileListPaneView: View {
    let title: String
    @ObservedObject var viewModel: PaneViewModel

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(.headline)

            HStack(spacing: 8) {
                TextField("Path", text: $viewModel.pathText)
                    .textFieldStyle(.roundedBorder)
                Button("Load") {
                    Task { await viewModel.load() }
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
}
