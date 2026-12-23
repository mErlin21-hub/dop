import DOpusCore
import SwiftUI
import AppKit

/// Thin strip showing mounted volumes plus quick-navigate buttons —
/// mirrors the bottom-right device gadgets of the original DOpus 4.
struct DriveStripView: View {

    let onNavigate: (URL) -> Void
    let onParent: () -> Void

    @State private var volumes: [VolumeItem] = []

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 4) {
                DriveGadget(icon: "arrow.up", label: nil, tooltip: "Parent directory") {
                    onParent()
                }
                DriveGadget(icon: "house", label: nil, tooltip: "Home folder") {
                    onNavigate(URL(fileURLWithPath: NSHomeDirectory()))
                }

                Divider()
                    .padding(.vertical, 3)
                    .frame(height: 14)

                ForEach(volumes) { vol in
                    DriveGadget(
                        icon: vol.isRoot ? "internaldrive" : "externaldrive",
                        label: vol.name,
                        tooltip: vol.url.path
                    ) {
                        onNavigate(vol.url)
                    }
                }
            }
        }
        .fixedSize(horizontal: false, vertical: true)
        .onAppear { loadVolumes() }
        .onReceive(
            NSWorkspace.shared.notificationCenter
                .publisher(for: NSNotification.Name("NSWorkspaceDidMountNotification"))
        ) { _ in loadVolumes() }
        .onReceive(
            NSWorkspace.shared.notificationCenter
                .publisher(for: NSNotification.Name("NSWorkspaceDidUnmountNotification"))
        ) { _ in loadVolumes() }
    }

    // MARK: - Volume loading

    private func loadVolumes() {
        let keys: [URLResourceKey] = [.volumeNameKey, .volumeIsRootFileSystemKey]
        let urls = FileManager.default.mountedVolumeURLs(
            includingResourceValuesForKeys: keys,
            options: .skipHiddenVolumes
        ) ?? []
        volumes = urls.compactMap { url -> VolumeItem? in
            let res = try? url.resourceValues(forKeys: Set(keys))
            let name = res?.volumeName ?? url.lastPathComponent
            let isRoot = res?.volumeIsRootFileSystem ?? (url.path == "/")
            return VolumeItem(name: name, url: url, isRoot: isRoot)
        }
    }
}

// MARK: - Volume model

private struct VolumeItem: Identifiable {
    let id = UUID()
    let name: String
    let url: URL
    let isRoot: Bool
}

// MARK: - Single gadget button

private struct DriveGadget: View {
    let icon: String
    let label: String?
    let tooltip: String
    let action: () -> Void

    @State private var isHovered = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 4) {
                Image(systemName: icon)
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(isHovered ? Color.accentColor : Color.secondary)
                if let label {
                    Text(label)
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(isHovered ? Color.accentColor : Color.primary)
                        .lineLimit(1)
                }
            }
            .padding(.horizontal, label == nil ? 6 : 7)
            .frame(height: 19)
            .background(
                RoundedRectangle(cornerRadius: 4)
                    .fill(isHovered
                          ? Color.accentColor.opacity(0.14)
                          : Color.primary.opacity(0.06))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 4)
                    .stroke(Color.primary.opacity(isHovered ? 0.18 : 0.08), lineWidth: 0.5)
            )
        }
        .buttonStyle(.plain)
        .help(tooltip)
        .onHover { isHovered = $0 }
    }
}
