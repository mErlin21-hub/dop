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
    private var childCancellables: [ObjectIdentifier: AnyCancellable] = [:]

    package init(initialPath: String, fileSystem: FileSystemActor, paneLabel: String = "") {
        self.fileSystem = fileSystem
        self.paneLabel = paneLabel
        let initial = PaneViewModel(initialPath: initialPath, fileSystem: fileSystem, paneLabel: paneLabel)
        self.tabs = [initial]
        observe(initial)
    }

    package var active: PaneViewModel { tabs[activeTabIndex] }

    private func observe(_ pane: PaneViewModel) {
        let key = ObjectIdentifier(pane)
        childCancellables[key] = pane.objectWillChange.sink { [weak self] _ in
            self?.objectWillChange.send()
        }
    }

    package func newTab(path: String? = nil) {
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
        observe(vm)
        tabs.append(vm)
        activeTabIndex = tabs.count - 1
        Task { await vm.load() }
    }

    package func closeTab(at index: Int) {
        guard tabs.count > 1, tabs.indices.contains(index) else { return }
        let removed = tabs.remove(at: index)
        childCancellables.removeValue(forKey: ObjectIdentifier(removed))?.cancel()
        removed.cleanup()
        if index < activeTabIndex {
            activeTabIndex -= 1
        } else if activeTabIndex >= tabs.count {
            activeTabIndex = tabs.count - 1
        }
    }

    package func switchToTab(_ index: Int) {
        guard index >= 0, index < tabs.count else { return }
        activeTabIndex = index
    }

    package func cleanupAll() {
        for tab in tabs {
            tab.cleanup()
        }
        childCancellables.removeAll()
    }
}
