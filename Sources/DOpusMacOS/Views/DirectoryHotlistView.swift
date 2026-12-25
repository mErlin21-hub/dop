import DOpusCore
import SwiftUI

/// Keyboard-driven quick-jump directory hotlist (`⌘J`) uniting Favorites,
/// Recent Folders, Quick Locations, and Mounted Volumes.
struct DirectoryHotlistView: View {
    let onNavigate: (URL) -> Void
    let onClose: () -> Void

    @ObservedObject private var favorites = FavoritesStore.shared
    @ObservedObject private var recents = RecentFoldersStore.shared

    @State private var query: String = ""
    @State private var selectedIndex: Int = 0
    @FocusState private var searchFocused: Bool

    private struct HotlistItem: Identifiable, Hashable {
        let id: String
        let group: String
        let title: String
        let path: String
        let icon: String
    }

    private var allItems: [HotlistItem] {
        var items: [HotlistItem] = []

        for fav in favorites.favorites {
            items.append(HotlistItem(
                id: "fav:\(fav.id.uuidString)",
                group: "Favorites",
                title: fav.name,
                path: fav.path,
                icon: "star.fill"
            ))
        }

        let favPaths = Set(favorites.favorites.map(\.path))
        for path in recents.paths where !favPaths.contains(path) {
            let name = URL(fileURLWithPath: path).lastPathComponent
            items.append(HotlistItem(
                id: "recent:\(path)",
                group: "Recent",
                title: name.isEmpty ? path : name,
                path: path,
                icon: "clock"
            ))
        }

        let home = FileManager.default.homeDirectoryForCurrentUser
        let quickSpots: [(String, URL, String)] = [
            ("Home", home, "house"),
            ("Desktop", home.appendingPathComponent("Desktop"), "menubar.dock.rectangle"),
            ("Documents", home.appendingPathComponent("Documents"), "doc"),
            ("Downloads", home.appendingPathComponent("Downloads"), "arrow.down.circle")
        ]
        for (label, url, icon) in quickSpots {
            items.append(HotlistItem(
                id: "quick:\(url.path)",
                group: "Locations",
                title: label,
                path: url.path,
                icon: icon
            ))
        }

        let volumeKeys: [URLResourceKey] = [.volumeNameKey, .volumeIsRootFileSystemKey]
        let volumeURLs = FileManager.default.mountedVolumeURLs(
            includingResourceValuesForKeys: volumeKeys,
            options: .skipHiddenVolumes
        ) ?? []
        for url in volumeURLs {
            let vals = try? url.resourceValues(forKeys: Set(volumeKeys))
            let name = vals?.volumeName ?? url.lastPathComponent
            let isRoot = vals?.volumeIsRootFileSystem ?? (url.path == "/")
            items.append(HotlistItem(
                id: "vol:\(url.path)",
                group: "Volumes",
                title: name.isEmpty ? url.path : name,
                path: url.path,
                icon: isRoot ? "internaldrive" : "externaldrive"
            ))
        }

        return items
    }

    private var filteredItems: [HotlistItem] {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return allItems }
        return allItems.filter {
            $0.title.localizedCaseInsensitiveContains(q) ||
            $0.path.localizedCaseInsensitiveContains(q) ||
            $0.group.localizedCaseInsensitiveContains(q)
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                Image(systemName: "bookmark.circle.fill")
                    .font(.title3)
                    .foregroundStyle(Color.accentColor)
                TextField("Jump to folder…", text: $query)
                    .textFieldStyle(.plain)
                    .font(.system(size: 14))
                    .focused($searchFocused)
                    .accessibilityIdentifier("hotlist.searchField")
                    .onSubmit { acceptSelection() }
                    .onKeyPress(.downArrow) {
                        moveSelection(by: 1)
                        return .handled
                    }
                    .onKeyPress(.upArrow) {
                        moveSelection(by: -1)
                        return .handled
                    }
                    .onKeyPress(.escape) {
                        onClose()
                        return .handled
                    }
                Button("Close", action: onClose)
                    .buttonStyle(.borderless)
                    .font(.caption)
                    .keyboardShortcut(.cancelAction)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 12)

            Divider()

            if filteredItems.isEmpty {
                VStack(spacing: 6) {
                    Image(systemName: "folder.badge.questionmark")
                        .font(.title2)
                        .foregroundStyle(.tertiary)
                    Text("No matching folders")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollViewReader { proxy in
                    ScrollView {
                        LazyVStack(alignment: .leading, spacing: 2) {
                            ForEach(Array(filteredItems.enumerated()), id: \.element.id) { idx, item in
                                let isSelected = idx == selectedIndex
                                Button {
                                    jump(to: item)
                                } label: {
                                    HStack(spacing: 10) {
                                        Image(systemName: item.icon)
                                            .font(.system(size: 12))
                                            .foregroundStyle(isSelected ? Color.accentColor : .secondary)
                                            .frame(width: 18)
                                        VStack(alignment: .leading, spacing: 1) {
                                            Text(item.title)
                                                .font(.system(size: 13, weight: .medium))
                                                .foregroundStyle(.primary)
                                                .lineLimit(1)
                                            Text(item.path)
                                                .font(.caption2)
                                                .foregroundStyle(.secondary)
                                                .lineLimit(1)
                                                .truncationMode(.middle)
                                        }
                                        Spacer()
                                        Text(item.group)
                                            .font(.caption2)
                                            .foregroundStyle(.tertiary)
                                    }
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 6)
                                    .background(
                                        RoundedRectangle(cornerRadius: 6)
                                            .fill(isSelected ? Color.accentColor.opacity(0.16) : Color.clear)
                                    )
                                }
                                .buttonStyle(.plain)
                                .id(idx)
                            }
                        }
                        .padding(8)
                    }
                    .onChange(of: selectedIndex) { _, newIdx in
                        proxy.scrollTo(newIdx, anchor: .center)
                    }
                }
            }

            Divider()

            HStack {
                Text("↑/↓ Navigate · ↩ Jump · Esc Close")
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
                Spacer()
                if !recents.paths.isEmpty {
                    Button("Clear Recent") {
                        recents.clear()
                    }
                    .buttonStyle(.borderless)
                    .font(.caption2)
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 7)
        }
        .frame(width: 520, height: 390)
        .accessibilityIdentifier("sheet.hotlist")
        .onAppear {
            selectedIndex = 0
            searchFocused = true
        }
        .onChange(of: query) { _, _ in
            selectedIndex = 0
        }
    }

    private func moveSelection(by delta: Int) {
        let count = filteredItems.count
        guard count > 0 else { return }
        selectedIndex = max(0, min(count - 1, selectedIndex + delta))
    }

    private func acceptSelection() {
        let list = filteredItems
        guard !list.isEmpty else { return }
        let idx = max(0, min(list.count - 1, selectedIndex))
        jump(to: list[idx])
    }

    private func jump(to item: HotlistItem) {
        onNavigate(URL(fileURLWithPath: item.path))
        onClose()
    }
}
