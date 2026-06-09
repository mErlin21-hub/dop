import DOpusCore
import SwiftUI

struct TabBarView: View {
    @ObservedObject var tabs: TabbedPane

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 1) {
                ForEach(tabs.tabs.indices, id: \.self) { idx in
                    TabItemButton(
                        title: tabTitle(for: tabs.tabs[idx]),
                        isActive: idx == tabs.activeTabIndex,
                        canClose: tabs.tabs.count > 1,
                        onSelect: { tabs.switchToTab(idx) },
                        onClose: { tabs.closeTab(at: idx) }
                    )
                }

                Button(action: { tabs.newTab() }) {
                    Image(systemName: "plus")
                        .font(.system(size: 11, weight: .medium))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 6)
                }
                .buttonStyle(.plain)
                .help("New Tab (⌘T)")

                Spacer(minLength: 0)
            }
            .padding(.horizontal, 4)
        }
        .frame(height: 30)
        .background(Color.secondary.opacity(0.08))
    }

    private func tabTitle(for vm: PaneViewModel) -> String {
        let last = URL(fileURLWithPath: vm.pathText).lastPathComponent
        return last.isEmpty ? "/" : last
    }
}

private struct TabItemButton: View {
    let title: String
    let isActive: Bool
    let canClose: Bool
    let onSelect: () -> Void
    let onClose: () -> Void

    var body: some View {
        HStack(spacing: 2) {
            Button(action: onSelect) {
                Text(title)
                    .font(.system(size: 12))
                    .lineLimit(1)
                    .padding(.horizontal, canClose ? 6 : 10)
                    .padding(.vertical, 4)
                    .frame(maxWidth: 140)
            }
            .buttonStyle(.plain)

            if canClose {
                Button(action: onClose) {
                    Image(systemName: "xmark")
                        .font(.system(size: 9, weight: .bold))
                }
                .buttonStyle(.plain)
                .padding(.trailing, 6)
            }
        }
        .background(isActive ? Color.accentColor.opacity(0.15) : Color.clear)
        .clipShape(RoundedRectangle(cornerRadius: 5))
        .overlay(
            RoundedRectangle(cornerRadius: 5)
                .stroke(isActive ? Color.accentColor.opacity(0.4) : Color.clear, lineWidth: 1)
        )
    }
}
