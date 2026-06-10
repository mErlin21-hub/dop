import SwiftUI
import DOpusCore

/// Search UI component with input field and results display.
package struct SearchUIView: View {
    @ObservedObject var paneVM: PaneViewModel
    @State private var searchText: String = ""
    @State private var isSearching: Bool = false
    @State private var searchMatches: [SearchMatch] = []
    @State private var contentSearchActive: Bool = false

    private let searchActor = SearchActor()

    package var body: some View {
        VStack(spacing: 8) {
            // Search input bar
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass")
                    .foregroundColor(.secondary)

                TextField("Search files or content...", text: $searchText)
                    .textFieldStyle(.roundedBorder)
                    .onSubmit {
                        performSearch()
                    }

                if isSearching {
                    ProgressView()
                        .scaleEffect(0.8)
                } else if !searchText.isEmpty {
                    Button(action: { searchText = ""; searchMatches = []; contentSearchActive = false }) {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundColor(.secondary)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(8)
            .background(Color(.controlBackgroundColor))
            .cornerRadius(6)

            // Search mode toggle
            if !searchText.isEmpty {
                Text("Content Search")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            // Results display
            if isSearching {
                VStack(spacing: 8) {
                    ProgressView()
                    Text("Searching...")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(Color(.controlBackgroundColor).opacity(0.5))
            } else if !searchMatches.isEmpty {
                List(searchMatches, id: \.file.id) { match in
                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Image(systemName: match.file.isDirectory ? "folder" : "doc")
                                .foregroundColor(.blue)
                            Text(match.file.name)
                                .font(.body)
                                .fontWeight(.medium)
                            Spacer()
                            if !match.file.isDirectory {
                                Text(match.file.sizeText)
                                    .font(.caption)
                                    .foregroundColor(.secondary)
                            }
                        }

                        if !match.lineText.isEmpty {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Line \(match.lineNumber): \(match.lineText)")
                                    .font(.caption)
                                    .lineLimit(2)
                                    .truncationMode(.tail)
                                    .foregroundColor(.secondary)

                                if !match.context.isEmpty {
                                    ForEach(match.context, id: \.self) { ctx in
                                        Text(ctx)
                                            .font(.caption2)
                                            .foregroundStyle(.secondary)
                                    }
                                }
                            }
                            .padding(.top, 4)
                        }
                    }
                    .onTapGesture {
                        Task {
                            await paneVM.navigateTo(match.file.url)
                        }
                    }
                }
            }
        }
    }

    private func performSearch() {
        guard !searchText.isEmpty else { return }

        isSearching = true
        searchMatches = []

        Task {
            defer { isSearching = false }

            // Always use content search (Spotlight integration deferred to future phase)
            do {
                for try await match in searchActor.searchContent(
                    pattern: NSRegularExpression.escapedPattern(for: searchText),
                    in: paneVM.currentURL,
                    options: SearchOptions()
                ) {
                    await MainActor.run {
                        searchMatches.append(match)
                    }
                }
            } catch {
                await MainActor.run {
                    searchMatches = []
                }
            }
        }
    }
}

#Preview {
    SearchUIView(paneVM: PaneViewModel(
        initialPath: FileManager.default.homeDirectoryForCurrentUser.path,
        fileSystem: FileSystemActor()
    ))
}
