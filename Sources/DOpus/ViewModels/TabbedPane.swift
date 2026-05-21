import Foundation
import SwiftUI

/// Wraps multiple PaneViewModel tabs for one side of the split view.
@MainActor
final class TabbedPane: ObservableObject {
    @Published var tabs: [PaneViewModel]
    @Published var activeTabIndex: Int = 0

    private let fileSystem: FileSystemActor

    init(initialPath: String, fileSystem: FileSystemActor) {
        self.fileSystem = fileSystem
        self.tabs = [PaneViewModel(initialPath: initialPath, fileSystem: fileSystem)]
    }

    var active: PaneViewModel { tabs[activeTabIndex] }

    func newTab(path: String? = nil) {
        let p = path ?? active.pathText
        let vm = PaneViewModel(initialPath: p, fileSystem: fileSystem)
        tabs.append(vm)
        activeTabIndex = tabs.count - 1
        Task { await vm.load() }
    }

    func closeTab(at index: Int) {
        guard tabs.count > 1 else { return }
        tabs.remove(at: index)
        if activeTabIndex >= tabs.count { activeTabIndex = tabs.count - 1 }
    }

    func switchToTab(_ index: Int) {
        guard index >= 0, index < tabs.count else { return }
        activeTabIndex = index
    }
}
