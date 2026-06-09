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
                Text("Favorites")
                    .font(.headline)
                    .padding(.leading, 12)
                    .padding(.vertical, 8)
                Spacer()
                Button {
                    store.add(path: activePath)
                } label: {
                    Image(systemName: "plus")
                        .font(.system(size: 12))
                }
                .buttonStyle(.plain)
                .padding(.trailing, 10)
                .help("Add current folder to Favorites")
            }

            Divider()

            if store.favorites.isEmpty {
                Spacer()
                Text("No favorites yet.\nClick + to add the current folder.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .padding()
                Spacer()
            } else {
                List {
                    ForEach(store.favorites) { fav in
                        FavoriteRow(favorite: fav, onNavigate: { onNavigate(fav.path) })
                    }
                    .onMove { store.move(fromOffsets: $0, toOffset: $1) }
                    .onDelete { idxs in
                        idxs.forEach { store.remove(id: store.favorites[$0].id) }
                    }
                }
                .listStyle(.plain)
            }
        }
        .frame(width: 180)
    }
}

private struct FavoriteRow: View {
    let favorite: Favorite
    let onNavigate: () -> Void

    var body: some View {
        Button(action: onNavigate) {
            HStack(spacing: 6) {
                Image(systemName: "folder.fill")
                    .foregroundStyle(.yellow)
                    .font(.system(size: 12))
                VStack(alignment: .leading, spacing: 1) {
                    Text(favorite.name)
                        .font(.system(size: 12))
                        .lineLimit(1)
                    Text(favorite.path)
                        .font(.system(size: 10))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
                Spacer()
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .contextMenu {
            Button("Remove from Favorites") {
                FavoritesStore.shared.remove(id: favorite.id)
            }
        }
    }
}
