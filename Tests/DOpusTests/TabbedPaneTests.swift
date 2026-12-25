import Combine
import Foundation
import XCTest
@testable import DOpusCore

@MainActor
final class TabbedPaneTests: XCTestCase {

    private var tempRoot: URL!
    private var dirA: URL!
    private var dirB: URL!

    override func setUp() async throws {
        tempRoot = FileManager.default.temporaryDirectory
            .appendingPathComponent("DOpusTabbedPaneTests-\(UUID().uuidString)")
        dirA = tempRoot.appendingPathComponent("DirA")
        dirB = tempRoot.appendingPathComponent("DirB")
        try FileManager.default.createDirectory(at: dirA, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: dirB, withIntermediateDirectories: true)
        try Data("a".utf8).write(to: dirA.appendingPathComponent("alpha.txt"))
        try Data("b".utf8).write(to: dirA.appendingPathComponent("beta.log"))
        try Data("c".utf8).write(to: dirB.appendingPathComponent("gamma.txt"))
    }

    override func tearDown() async throws {
        if let tempRoot {
            try? FileManager.default.removeItem(at: tempRoot)
        }
    }

    func testChildObjectWillChangeForwardsToTabbedPane() async {
        let tabs = TabbedPane(initialPath: dirA.path, fileSystem: FileSystemActor())
        var changeCount = 0
        let cancellable = tabs.objectWillChange.sink { _ in
            changeCount += 1
        }
        defer { cancellable.cancel() }

        tabs.active.pathText = dirB.path
        XCTAssertGreaterThan(changeCount, 0)
    }

    func testNewTabDoesNotOverrideWithSavedPanePath() async {
        let label = "test-\(UUID().uuidString)"
        let key = "pane.\(label).path"
        UserDefaults.standard.set(dirB.path, forKey: key)
        defer { UserDefaults.standard.removeObject(forKey: key) }

        let tabs = TabbedPane(initialPath: dirA.path, fileSystem: FileSystemActor(), paneLabel: label)
        tabs.newTab(path: dirA.path)
        XCTAssertEqual(tabs.tabs.count, 2)
        XCTAssertEqual(tabs.active.currentURL.standardizedFileURL, dirA.standardizedFileURL)
        tabs.cleanupAll()
    }

    func testNewTabInsideArchiveUsesArchiveParentDirectory() async {
        let tabs = TabbedPane(initialPath: dirA.path, fileSystem: FileSystemActor())
        let fakeArchive = dirA.appendingPathComponent("sample.zip")
        tabs.active.isInsideArchive = true
        tabs.active.archiveURL = fakeArchive
        tabs.active.pathText = fakeArchive.path + " [Archive]"

        tabs.newTab()
        XCTAssertEqual(tabs.tabs.count, 2)
        XCTAssertEqual(tabs.active.currentURL.standardizedFileURL, dirA.standardizedFileURL)
        XCTAssertFalse(tabs.active.isInsideArchive)
        tabs.cleanupAll()
    }

    func testCloseTabAdjustsActiveIndex() {
        let tabs = TabbedPane(initialPath: dirA.path, fileSystem: FileSystemActor())
        tabs.newTab(path: dirA.path)
        tabs.newTab(path: dirB.path)
        // activeTabIndex is 2 (dirB)
        XCTAssertEqual(tabs.activeTabIndex, 2)

        tabs.closeTab(at: 0)
        XCTAssertEqual(tabs.tabs.count, 2)
        XCTAssertEqual(tabs.activeTabIndex, 1)
        XCTAssertEqual(tabs.active.currentURL.standardizedFileURL, dirB.standardizedFileURL)

        tabs.closeTab(at: 1)
        XCTAssertEqual(tabs.tabs.count, 1)
        XCTAssertEqual(tabs.activeTabIndex, 0)

        // Closing last tab is a no-op
        tabs.closeTab(at: 0)
        XCTAssertEqual(tabs.tabs.count, 1)
        tabs.cleanupAll()
    }

    func testQuickFilterPrunesSelectionAndScopesSelectAll() async {
        let pane = PaneViewModel(initialPath: dirA.path, fileSystem: FileSystemActor())
        await pane.load()

        pane.selectAll()
        XCTAssertEqual(pane.selectedRealCount, 2)

        pane.quickFilter = "alpha"
        XCTAssertEqual(pane.selectedRealCount, 1)
        XCTAssertEqual(pane.selectedEntry?.name, "alpha.txt")

        pane.selectedIDs = []
        pane.selectAll()
        XCTAssertEqual(pane.selectedRealCount, 1)
        XCTAssertEqual(pane.selectedEntry?.name, "alpha.txt")

        pane.invertSelection()
        XCTAssertTrue(pane.selectedIDs.isEmpty)
        pane.cleanup()
    }

    func testSelectedEntryIsDeterministicWithParentAndFile() async {
        let pane = PaneViewModel(initialPath: dirA.path, fileSystem: FileSystemActor())
        await pane.load()
        guard let alpha = pane.entries.first(where: { $0.name == "alpha.txt" }) else {
            return XCTFail("Expected alpha.txt")
        }

        pane.selectedIDs = [FileEntry.parentNavigationID, alpha.id]
        XCTAssertEqual(pane.selectedEntry?.id, alpha.id)
        XCTAssertEqual(pane.selectedEntryForOpen?.id, alpha.id)
        pane.selectedIDs = [FileEntry.parentNavigationID]
        XCTAssertEqual(pane.selectedEntryForOpen?.id, FileEntry.parentNavigationID)
        pane.cleanup()
    }

    func testNavigateToRegularFileSelectsItInParentDir() async {
        let pane = PaneViewModel(initialPath: dirB.path, fileSystem: FileSystemActor())
        await pane.load()

        let fileURL = dirA.appendingPathComponent("beta.log")
        await pane.navigateTo(fileURL)
        XCTAssertEqual(pane.currentURL.standardizedFileURL, dirA.standardizedFileURL)
        XCTAssertEqual(pane.selectedEntry?.name, "beta.log")
        pane.cleanup()
    }

    func testRenameRejectsInvalidNames() async {
        let pane = PaneViewModel(initialPath: dirA.path, fileSystem: FileSystemActor())
        await pane.load()
        guard let alpha = pane.entries.first(where: { $0.name == "alpha.txt" }) else {
            return XCTFail("Expected alpha.txt")
        }

        for badName in ["bad/name.txt", ".", ".."] {
            pane.errorMessage = nil
            await pane.rename(alpha, to: badName)
            XCTAssertNotNil(pane.errorMessage, "Expected error for '\(badName)'")
            XCTAssertTrue(FileManager.default.fileExists(atPath: alpha.url.path))
        }
        pane.cleanup()
    }
}
