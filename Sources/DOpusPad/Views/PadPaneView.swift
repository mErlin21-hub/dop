#if canImport(UIKit)
import SwiftUI
import DOpusCore

/// A single file-list pane for the iPad/iPhone UI.
struct PadPaneView: View {
    @ObservedObject var viewModel: PaneViewModel
    let isActive: Bool
    let onActivate: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            // Path bar
            HStack(spacing: 8) {
                Button { Task { await viewModel.goBack() } } label: {
                    Image(systemName: "chevron.left")
                }
                .disabled(!viewModel.canGoBack)

                Button { Task { await viewModel.goForward() } } label: {
                    Image(systemName: "chevron.right")
                }
                .disabled(!viewModel.canGoForward)

                Button { Task { await viewModel.goUp() } } label: {
                    Image(systemName: "arrow.up")
                }

                Text(viewModel.currentURL.lastPathComponent.isEmpty
                     ? viewModel.currentURL.path
                     : viewModel.currentURL.lastPathComponent)
                    .font(.headline)
                    .lineLimit(1)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(isActive ? Color.accentColor.opacity(0.1) : Color(UIColor.secondarySystemBackground))

            if viewModel.isLoading {
                ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if let err = viewModel.errorMessage {
                Text(err).foregroundStyle(.red).padding()
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                List(viewModel.displayedEntries, id: \.id, selection: $viewModel.selectedIDs) { entry in
                    PadEntryRow(entry: entry)
                        .contentShape(Rectangle())
                        .onTapGesture {
                            onActivate()
                            if entry.isDirectory {
                                Task { await viewModel.openEntryIfDirectory(entry) }
                            } else {
                                viewModel.openSelected()
                            }
                        }
                }
                .listStyle(.plain)
                .environment(\.editMode, .constant(.active))
            }

            // Status bar
            HStack {
                Text("\(viewModel.displayedEntries.count)/\(viewModel.entries.count) items")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Spacer()
                if !viewModel.selectedIDs.isEmpty {
                    Text("\(viewModel.selectedIDs.count) selected")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 4)
            .background(Color(UIColor.secondarySystemBackground))
        }
        .overlay(
            RoundedRectangle(cornerRadius: 0)
                .stroke(isActive ? Color.accentColor : Color.clear, lineWidth: 2)
        )
    }
}

private struct PadEntryRow: View {
    let entry: FileEntry

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: entry.isDirectory ? "folder.fill" : "doc")
                .foregroundStyle(entry.isDirectory ? .yellow : .secondary)
                .frame(width: 24)
            VStack(alignment: .leading, spacing: 2) {
                Text(entry.name).lineLimit(1)
                if !entry.isDirectory {
                    Text(entry.sizeText)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            Spacer()
            if let date = entry.modificationDate {
                Text(date, style: .date)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 4)
    }
}
#endif
