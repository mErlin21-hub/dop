import DOpusCore
import SwiftUI

/// Search UI component supporting Spotlight filename search and recursive content search.
package struct SearchUIView: View {
    private enum SearchMode: String, CaseIterable, Identifiable {
        case filename = "Filename"
        case content = "Content"
        var id: String { rawValue }
    }

    @ObservedObject var paneVM: PaneViewModel
    var onFeedToPane: (([FileEntry], String) -> Void)? = nil
    @State private var searchText: String = ""
    @State private var searchMode: SearchMode = .filename
    @State private var useRegex: Bool = false
    @State private var isSearching: Bool = false
    @State private var hasSearched: Bool = false
    @State private var searchMatches: [SearchMatch] = []
    @State private var searchTask: Task<Void, Never>?
    @State private var errorText: String?

    private let searchActor = SearchActor()

    package var body: some View {
        VStack(spacing: 6) {
            // Search input bar + mode picker + actions
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)

                TextField("Search files or content...", text: $searchText)
                    .textFieldStyle(.roundedBorder)
                    .font(.system(size: 12))
                    .onSubmit {
                        performSearch()
                    }

                Picker("", selection: $searchMode) {
                    ForEach(SearchMode.allCases) { mode in
                        Text(mode.rawValue).tag(mode)
                    }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .frame(width: 150)

                if searchMode == .content {
                    Toggle("Regex", isOn: $useRegex)
                        .toggleStyle(.checkbox)
                        .font(.caption)
                }

                if isSearching {
                    ProgressView()
                        .controlSize(.small)
                    Button("Cancel") {
                        cancelSearch()
                    }
                    .buttonStyle(.borderless)
                    .font(.caption)
                } else if !searchText.isEmpty || hasSearched {
                    Button {
                        clearSearch()
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundStyle(.secondary)
                    }
                    .buttonStyle(.plain)
                    .help("Clear search")
                }
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 6)
            .background(Color(.controlBackgroundColor))
            .cornerRadius(6)

            if let errorText {
                Text(errorText)
                    .font(.caption)
                    .foregroundStyle(.red)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 8)
            }

            // Live results area (collapsed when idle)
            if isSearching || hasSearched {
                if !searchMatches.isEmpty {
                    HStack(spacing: 8) {
                        Text("\(searchMatches.count) match\(searchMatches.count == 1 ? "" : "es")")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                        Spacer()
                        if let onFeedToPane {
                            Button {
                                var seen = Set<String>()
                                let uniqueEntries = searchMatches.map(\.file).filter { seen.insert($0.id).inserted }
                                let q = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
                                onFeedToPane(uniqueEntries, q)
                            } label: {
                                Label("Feed to Pane", systemImage: "arrow.down.doc")
                                    .font(.caption.weight(.medium))
                            }
                            .buttonStyle(.bordered)
                            .controlSize(.small)
                            .help("Load search results into the pane for bulk copy, move, rename, or delete")
                            .accessibilityIdentifier("search.feedToPane")
                        }
                    }
                    .padding(.horizontal, 8)

                    List(searchMatches) { match in
                        VStack(alignment: .leading, spacing: 3) {
                            HStack(spacing: 6) {
                                Image(systemName: match.file.isDirectory ? "folder.fill" : "doc")
                                    .foregroundStyle(match.file.isDirectory ? Color.accentColor : Color.secondary)
                                    .font(.system(size: 11))
                                Text(match.file.name)
                                    .font(.system(size: 12, weight: .medium))
                                    .lineLimit(1)
                                Spacer()
                                if !match.file.isDirectory {
                                    Text(match.file.sizeText)
                                        .font(.caption2)
                                        .monospacedDigit()
                                        .foregroundStyle(.secondary)
                                }
                            }

                            if !match.lineText.isEmpty {
                                Text("Line \(match.lineNumber): \(match.lineText)")
                                    .font(.caption)
                                    .lineLimit(2)
                                    .truncationMode(.tail)
                                    .foregroundStyle(.secondary)
                            } else {
                                Text(match.file.url.deletingLastPathComponent().path)
                                    .font(.caption2)
                                    .lineLimit(1)
                                    .truncationMode(.head)
                                    .foregroundStyle(.tertiary)
                            }
                        }
                        .contentShape(Rectangle())
                        .onTapGesture {
                            Task {
                                await paneVM.navigateTo(match.file.url)
                            }
                        }
                    }
                    .listStyle(.plain)
                    .frame(height: 140)
                } else if isSearching {
                    HStack(spacing: 6) {
                        ProgressView()
                            .controlSize(.small)
                        Text("Searching...")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity, minHeight: 34)
                } else {
                    Text("No matches found")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, minHeight: 30)
                }
            }
        }
        .padding(.vertical, 4)
        .onDisappear {
            cancelSearch()
        }
    }

    private func cancelSearch() {
        searchTask?.cancel()
        searchTask = nil
        isSearching = false
    }

    private func clearSearch() {
        cancelSearch()
        searchText = ""
        searchMatches = []
        hasSearched = false
        errorText = nil
    }

    private func performSearch() {
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return }

        cancelSearch()
        searchMatches = []
        errorText = nil
        isSearching = true
        hasSearched = true

        let scope = paneVM.isInsideArchive
            ? (paneVM.archiveURL?.deletingLastPathComponent() ?? paneVM.currentURL)
            : paneVM.currentURL
        let mode = searchMode

        searchTask = Task {
            defer {
                if !Task.isCancelled {
                    isSearching = false
                }
            }

            do {
                switch mode {
                case .filename:
                    for try await entry in searchActor.searchSpotlight(query: query, in: scope) {
                        try Task.checkCancellation()
                        searchMatches.append(
                            SearchMatch(file: entry, lineNumber: 0, lineText: "")
                        )
                        if searchMatches.count >= 200 { break }
                    }
                case .content:
                    let pattern = useRegex ? query : NSRegularExpression.escapedPattern(for: query)
                    for try await match in searchActor.searchContent(
                        pattern: pattern,
                        in: scope,
                        options: SearchOptions()
                    ) {
                        try Task.checkCancellation()
                        searchMatches.append(match)
                        if searchMatches.count >= 200 { break }
                    }
                }
            } catch is CancellationError {
                return
            } catch {
                errorText = error.localizedDescription
            }
        }
    }
}
