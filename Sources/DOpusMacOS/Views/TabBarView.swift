import DOpusCore
import SwiftUI
import AppKit

struct TabBarView: View {
    @ObservedObject var tabs: TabbedPane
    var isPaneActive: Bool = true

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 3) {
                ForEach(tabs.tabs.indices, id: \.self) { idx in
                    TabItemButton(
                        title: tabTitle(for: tabs.tabs[idx]),
                        isActive: idx == tabs.activeTabIndex,
                        isPaneActive: isPaneActive,
                        canClose: tabs.tabs.count > 1,
                        onSelect: { tabs.switchToTab(idx) },
                        onClose: { tabs.closeTab(at: idx) }
                    )
                }

                Button(action: { tabs.newTab() }) {
                    Image(systemName: "plus")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(.secondary)
                        .frame(width: 22, height: 22)
                        .background(
                            RoundedRectangle(cornerRadius: 5)
                                .fill(Color.primary.opacity(0.05))
                        )
                }
                .buttonStyle(.plain)
                .help("New Tab (⌘T)")

                Spacer(minLength: 0)
            }
            .padding(.horizontal, 6)
            .padding(.vertical, 4)
        }
        .frame(height: 32)
        .background(Color(NSColor.windowBackgroundColor).opacity(0.65))
    }

    private func tabTitle(for vm: PaneViewModel) -> String {
        let last = URL(fileURLWithPath: vm.pathText).lastPathComponent
        return last.isEmpty ? "/" : last
    }
}

private struct TabItemButton: View {
    let title: String
    let isActive: Bool
    let isPaneActive: Bool
    let canClose: Bool
    let onSelect: () -> Void
    let onClose: () -> Void

    @State private var isHovered = false

    var body: some View {
        HStack(spacing: 4) {
            Button(action: onSelect) {
                HStack(spacing: 5) {
                    Image(systemName: isActive ? "folder.fill" : "folder")
                        .font(.system(size: 10))
                        .foregroundStyle(isActive && isPaneActive ? Color.accentColor : Color.secondary)
                    Text(title)
                        .font(.system(size: 11.5, weight: isActive ? .semibold : .regular))
                        .foregroundStyle(isActive ? .primary : .secondary)
                        .lineLimit(1)
                }
                .padding(.leading, 8)
                .padding(.trailing, canClose && (isActive || isHovered) ? 2 : 8)
                .padding(.vertical, 4)
                .frame(maxWidth: 150)
            }
            .buttonStyle(.plain)

            if canClose && (isActive || isHovered) {
                Button(action: onClose) {
                    Image(systemName: "xmark")
                        .font(.system(size: 8.5, weight: .bold))
                        .foregroundStyle(.secondary)
                        .frame(width: 14, height: 14)
                }
                .buttonStyle(.plain)
                .padding(.trailing, 5)
                .help("Close Tab (⌘W)")
            }
        }
        .background(
            RoundedRectangle(cornerRadius: 6)
                .fill(
                    isActive
                        ? Color(NSColor.controlBackgroundColor)
                        : (isHovered ? Color.primary.opacity(0.06) : Color.clear)
                )
        )
        .overlay(
            RoundedRectangle(cornerRadius: 6)
                .stroke(
                    isActive
                        ? (isPaneActive ? Color.accentColor.opacity(0.35) : Color.primary.opacity(0.14))
                        : Color.clear,
                    lineWidth: 1
                )
        )
        .onHover { isHovered = $0 }
    }
}
