import Foundation
import SwiftUI

/// Wraps multiple PaneViewModel tabs for one side of the split view.
@MainActor
package final class TabbedPane: ObservableObject {
    @Published package var tabs: [PaneViewModel]
    @Published package var activeTabIndex: Int = 0

    private let fileSystem: FileSystemActor
    private let paneLabel: String

    package init(initialPath: String, fileSystem: FileSystemActor, paneLabel: String = "") {
        self.fileSystem = fileSystem
        self.paneLabel = paneLabel
        self.tabs = [PaneViewModel(initialPath: initialPath, fileSystem: fileSystem, paneLabel: paneLabel)]
    }

    package var active: PaneViewModel { tabs[activeTabIndex] }

    package func newTab(path: String? = nil) {
        let p = path ?? active.pathText
        let vm = PaneViewModel(initialPath: p, fileSystem: fileSystem, paneLabel: paneLabel)
        tabs.append(vm)
        activeTabIndex = tabs.count - 1
        Task { await vm.load() }
    }

    package func closeTab(at index: Int) {
        guard tabs.count > 1 else { return }
        tabs.remove(at: index)
        if activeTabIndex >= tabs.count { activeTabIndex = tabs.count - 1 }
    }

    package func switchToTab(_ index: Int) {
        guard index >= 0, index < tabs.count else { return }
        activeTabIndex = index
    }
}
