#if canImport(UIKit)
import SwiftUI
import DOpusCore

/// A single file-list pane for the iPad/iPhone UI.
struct PadPaneView: View {
    @ObservedObject var viewModel: PaneViewModel
    let isActive: Bool
    let onActivate: () -> Void
    let onDroppedURLs: ([URL], URL) -> Void

    init(
        viewModel: PaneViewModel,
        isActive: Bool,
        onActivate: @escaping () -> Void,
        onDroppedURLs: @escaping ([URL], URL) -> Void = { _, _ in }
    ) {
        self.viewModel = viewModel
        self.isActive = isActive
        self.onActivate = onActivate
        self.onDroppedURLs = onDroppedURLs
    }

    var body: some View {
        VStack(spacing: 0) {
            // Path bar
            HStack(spacing: 8) {
                Button { Task { await viewModel.goBack() } } label: {
                    Image(systemName: "chevron.left")
                        .font(.subheadline)
                }
                .disabled(!viewModel.canGoBack)

                Button { Task { await viewModel.goForward() } } label: {
                    Image(systemName: "chevron.right")
                        .font(.subheadline)
                }
                .disabled(!viewModel.canGoForward)

                Button { Task { await viewModel.goUp() } } label: {
                    Image(systemName: "arrow.up")
                        .font(.subheadline)
                }
                .disabled(!viewModel.canGoUp)

                Text(viewModel.currentURL.lastPathComponent.isEmpty
                     ? viewModel.currentURL.path
                     : viewModel.currentURL.lastPathComponent)
                    .font(.subheadline.weight(.semibold))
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
                    Group {
                        if entry.isParentNavigation {
                            PadEntryRow(entry: entry)
                        } else {
                            PadEntryRow(entry: entry)
                                .draggable(entry.url)
                        }
                    }
                    .contentShape(Rectangle())
                    .onTapGesture {
                        onActivate()
                        if entry.isParentNavigation {
                            Task { await viewModel.goUp() }
                        } else if entry.isDirectory || viewModel.isArchive(entry) {
                            Task { await viewModel.navigate(to: entry.url) }
                        } else if !viewModel.isInsideArchive {
                            Task { @MainActor in
                                await UIApplication.shared.open(entry.url)
                            }
                        }
                    }
                }
                .listStyle(.plain)
                .environment(\.editMode, .constant(.active))
            }

            // Status bar
            HStack {
                Text("\(viewModel.displayedItemCount)/\(viewModel.entries.count) items")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Spacer()
                if viewModel.selectedRealCount > 0 {
                    Text("\(viewModel.selectedRealCount) selected")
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
        .dropDestination(for: URL.self) { dropped, _ in
            onActivate()
            onDroppedURLs(dropped, viewModel.currentURL)
            return true
        }
    }
}

private struct PadEntryRow: View {
    let entry: FileEntry

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: entry.isParentNavigation ? "arrow.turn.left.up" : (entry.isDirectory ? "folder.fill" : "doc"))
                .foregroundStyle(entry.isParentNavigation ? .secondary : (entry.isDirectory ? .yellow : .secondary))
                .font(.subheadline)
                .frame(width: 20)
            VStack(alignment: .leading, spacing: 2) {
                Text(entry.name)
                    .font(.subheadline.weight(entry.isParentNavigation ? .medium : .regular))
                    .lineLimit(1)
                if !entry.isDirectory {
                    Text(entry.sizeText)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
            }
            Spacer()
            if let status = entry.gitStatus {
                GitStatusBadge(status: status)
            }
            if let date = entry.modificationDate {
                Text(date, style: .date)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 2)
    }
}

private struct GitStatusBadge: View {
    let status: GitStatus

    var body: some View {
        Text(symbol)
            .font(.caption2.weight(.semibold))
            .foregroundStyle(color)
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(color.opacity(0.14))
            .clipShape(Capsule())
    }

    private var symbol: String {
        switch status {
        case .untracked: return "U"
        case .modified: return "M"
        case .staged: return "S"
        case .unmodified: return "="
        case .conflicted: return "!"
        case .ignored: return "I"
        case .deleted: return "D"
        case .renamed: return "R"
        case .typeChanged: return "T"
        }
    }

    private var color: Color {
        switch status {
        case .untracked: return .blue
        case .modified: return .orange
        case .staged: return .green
        case .unmodified: return .secondary
        case .conflicted: return .red
        case .ignored: return .gray
        case .deleted: return .red
        case .renamed: return .mint
        case .typeChanged: return .purple
        }
    }
}
#endif
