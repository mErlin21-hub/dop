import SwiftUI
import AppKit

/// Thin strip below the button bar showing mounted volumes plus quick-navigate
/// buttons — mirrors the bottom-right device gadgets of the original DOpus 4.
///
/// - `^`  navigates the active pane to its parent directory
/// - `⌂`  navigates to the user's home folder
/// - One button per mounted (non-hidden) volume
struct DriveStripView: View {

    let onNavigate: (URL) -> Void
    let onParent: () -> Void

    @State private var volumes: [VolumeItem] = []

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 1) {
                // Fixed navigation gadgets
                DriveGadget(label: "^", tooltip: "Parent directory") {
                    onParent()
                }
                DriveGadget(label: "⌂", tooltip: "Home folder") {
                    onNavigate(URL(fileURLWithPath: NSHomeDirectory()))
                }

                Divider()
                    .padding(.vertical, 4)
                    .padding(.horizontal, 2)

                // Mounted volume buttons
                ForEach(volumes) { vol in
                    DriveGadget(label: vol.name, tooltip: vol.url.path) {
                        onNavigate(vol.url)
                    }
                }
            }
            .padding(.horizontal, 6)
        }
        .frame(height: 22)
        .background(Color(NSColor.windowBackgroundColor).opacity(0.85))
        .overlay(alignment: .top) {
            Divider()
        }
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
            return VolumeItem(name: name, url: url)
        }
    }
}

// MARK: - Volume model

private struct VolumeItem: Identifiable {
    let id = UUID()
    let name: String
    let url: URL
}

// MARK: - Single gadget button

private struct DriveGadget: View {
    let label: String
    let tooltip: String
    let action: () -> Void

    @State private var isHovered = false

    var body: some View {
        Button(action: action) {
            Text(label)
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(isHovered ? Color.accentColor : Color.primary)
                .lineLimit(1)
                .padding(.horizontal, 7)
                .frame(height: 18)
                .background(
                    RoundedRectangle(cornerRadius: 3)
                        .fill(isHovered
                              ? Color.accentColor.opacity(0.12)
                              : Color.secondary.opacity(0.08))
                )
        }
        .buttonStyle(.plain)
        .help(tooltip)
        .onHover { isHovered = $0 }
    }
}
