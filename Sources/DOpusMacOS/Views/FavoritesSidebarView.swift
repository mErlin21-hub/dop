import DOpusCore
import SwiftUI

struct FavoritesSidebarView: View {
    let onNavigate: (String) -> Void
    let activePath: String

    @ObservedObject private var store: FavoritesStore = FavoritesStore.shared

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            // Header
            HStack(spacing: 4) {
                Text("FAVORITES")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .padding(.leading, 12)
                Spacer()
                Button {
                    store.add(path: activePath)
                } label: {
                    Image(systemName: "plus")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(.secondary)
                        .frame(width: 22, height: 22)
                        .background(
                            RoundedRectangle(cornerRadius: 5)
                                .fill(Color.primary.opacity(0.05))
                        )
                }
                .buttonStyle(.plain)
                .padding(.trailing, 8)
                .help("Add current folder to Favorites")
            }
            .frame(height: 34)

            Divider()

            if store.favorites.isEmpty {
                Spacer()
                VStack(spacing: 8) {
                    Image(systemName: "star")
                        .font(.title2)
                        .foregroundStyle(.tertiary)
                    Text("No favorites yet.\nClick + to bookmark the current folder.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                }
                .padding()
                Spacer()
            } else {
                List {
                    ForEach(store.favorites) { fav in
                        FavoriteRow(
                            favorite: fav,
                            isActive: fav.path == activePath,
                            onNavigate: { onNavigate(fav.path) }
                        )
                        .listRowInsets(EdgeInsets(top: 2, leading: 6, bottom: 2, trailing: 6))
                        .listRowSeparator(.hidden)
                        .listRowBackground(Color.clear)
                    }
                    .onMove { store.move(fromOffsets: $0, toOffset: $1) }
                    .onDelete { idxs in
                        let ids = idxs.map { store.favorites[$0].id }
                        ids.forEach { store.remove(id: $0) }
                    }
                }
                .listStyle(.plain)
                .scrollContentBackground(.hidden)
                .padding(.top, 4)
            }
        }
        .frame(width: 196)
        .background(Color(NSColor.windowBackgroundColor))
    }
}

private struct FavoriteRow: View {
    let favorite: Favorite
    let isActive: Bool
    let onNavigate: () -> Void

    @State private var isHovered = false

    var body: some View {
        Button(action: onNavigate) {
            HStack(spacing: 8) {
                Image(systemName: "folder.fill")
                    .foregroundStyle(isActive ? Color.accentColor : Color(nsColor: .systemBlue))
                    .font(.system(size: 13))
                VStack(alignment: .leading, spacing: 1) {
                    Text(favorite.name)
                        .font(.system(size: 12, weight: isActive ? .semibold : .regular))
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                    Text(favorite.path)
                        .font(.system(size: 10))
                        .foregroundStyle(.tertiary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 5)
            .background(
                RoundedRectangle(cornerRadius: 6)
                    .fill(
                        isActive
                            ? Color.accentColor.opacity(0.16)
                            : (isHovered ? Color.primary.opacity(0.06) : Color.clear)
                    )
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
        .contextMenu {
            Button(role: .destructive) {
                FavoritesStore.shared.remove(id: favorite.id)
            } label: {
                Label("Remove from Favorites", systemImage: "trash")
            }
        }
    }
}
