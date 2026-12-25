import Combine
import Foundation
import SwiftUI

/// Wraps multiple PaneViewModel tabs for one side of the split view.
@MainActor
package final class TabbedPane: ObservableObject {
    @Published package var tabs: [PaneViewModel]
    @Published package var activeTabIndex: Int = 0

    private let fileSystem: FileSystemActor
    private let paneLabel: String
    private var activeCancellable: AnyCancellable?

    package init(initialPath: String, fileSystem: FileSystemActor, paneLabel: String = "") {
        self.fileSystem = fileSystem
        self.paneLabel = paneLabel
        let initial = PaneViewModel(initialPath: initialPath, fileSystem: fileSystem, paneLabel: paneLabel)
        self.tabs = [initial]
        observeActiveTab()
    }

    package var active: PaneViewModel { tabs[activeTabIndex] }

    private func observeActiveTab() {
        activeCancellable?.cancel()
        activeCancellable = active.objectWillChange.sink { [weak self] _ in
            self?.objectWillChange.send()
        }
    }

    package func newTab(path: String? = nil) {
        active.cancelInlineRename()
        let defaultPath: String
        if active.isInsideArchive {
            defaultPath = active.archiveURL?.deletingLastPathComponent().path ?? active.currentURL.path
        } else {
            defaultPath = active.currentURL.path
        }
        let vm = PaneViewModel(
            initialPath: path ?? defaultPath,
            fileSystem: fileSystem,
            paneLabel: paneLabel,
            restoreSavedPath: false
        )
        tabs.append(vm)
        activeTabIndex = tabs.count - 1
        observeActiveTab()
        Task { await vm.load() }
    }

    package func closeTab(at index: Int) {
        guard tabs.count > 1, tabs.indices.contains(index) else { return }
        let removed = tabs.remove(at: index)
        removed.cancelInlineRename()
        removed.cleanup()
        if index < activeTabIndex {
            activeTabIndex -= 1
        } else if activeTabIndex >= tabs.count {
            activeTabIndex = tabs.count - 1
        }
        observeActiveTab()
    }

    package func switchToTab(_ index: Int) {
        guard index >= 0, index < tabs.count, index != activeTabIndex else { return }
        active.cancelInlineRename()
        activeTabIndex = index
        observeActiveTab()
    }

    package func cleanupAll() {
        activeCancellable?.cancel()
        activeCancellable = nil
        for tab in tabs {
            tab.cleanup()
        }
    }
}
