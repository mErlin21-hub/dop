import XCTest
@testable import DOpusCore
import Foundation
import UniformTypeIdentifiers

@MainActor
final class ParentNavigationTests: XCTestCase {

    private var tempRoot: URL!
    private var childDir: URL!

    override func setUp() async throws {
        let base = FileManager.default.temporaryDirectory
            .appendingPathComponent("DOpusParentNavTests-\(UUID().uuidString)")
        tempRoot = base
        childDir = base.appendingPathComponent("Subfolder")
        try FileManager.default.createDirectory(at: childDir, withIntermediateDirectories: true)
        try Data("alpha".utf8).write(to: childDir.appendingPathComponent("alpha.txt"))
        try Data("beta-longer".utf8).write(to: childDir.appendingPathComponent("beta.txt"))
        try FileManager.default.createDirectory(
            at: childDir.appendingPathComponent("Nested"),
            withIntermediateDirectories: true
        )
    }

    override func tearDown() async throws {
        if let tempRoot {
            try? FileManager.default.removeItem(at: tempRoot)
        }
    }

    private func makePane(at url: URL) -> PaneViewModel {
        PaneViewModel(initialPath: url.path, fileSystem: FileSystemActor())
    }

    func testParentEntryPinnedFirstAcrossSortAndFilter() async {
        let pane = makePane(at: childDir)
        await pane.load()

        XCTAssertEqual(pane.displayedEntries.first?.isParentNavigation, true)
        XCTAssertEqual(pane.displayedEntries.first?.name, "..")
        XCTAssertEqual(pane.displayedEntries.first?.kindText, "Parent Folder")

        // Reverse name sort
        pane.sortDescriptors = [KeyPathComparator(\.name, order: .reverse)]
        XCTAssertEqual(pane.displayedEntries.first?.isParentNavigation, true)

        // Size sort
        pane.sortDescriptors = [KeyPathComparator(\.size, order: .reverse)]
        XCTAssertEqual(pane.displayedEntries.first?.isParentNavigation, true)

        // Modified date sort
        pane.sortDescriptors = [KeyPathComparator(\.sortableModificationDate, order: .forward)]
        XCTAssertEqual(pane.displayedEntries.first?.isParentNavigation, true)

        // Non-matching quick filter keeps `..` at top and reports 0 real items
        pane.quickFilter = "zzzz-no-match"
        XCTAssertEqual(pane.displayedEntries.count, 1)
        XCTAssertEqual(pane.displayedEntries.first?.isParentNavigation, true)
        XCTAssertEqual(pane.displayedItemCount, 0)
    }

    func testParentEntryOmittedAtRoot() {
        let pane = makePane(at: URL(fileURLWithPath: "/"))
        XCTAssertFalse(pane.canGoUp)
        XCTAssertNil(pane.parentNavigationEntry)
        XCTAssertFalse(pane.displayedEntries.contains(where: \.isParentNavigation))
    }

    func testParentEntryExcludedFromCountsAndSelectionActions() async {
        let pane = makePane(at: childDir)
        await pane.load()

        XCTAssertEqual(pane.entries.count, 3)
        XCTAssertEqual(pane.folderCount, 1)
        XCTAssertEqual(pane.fileCount, 2)
        XCTAssertEqual(pane.displayedItemCount, 3)

        pane.selectedIDs = [FileEntry.parentNavigationID]
        XCTAssertTrue(pane.selectedURLs().isEmpty)
        XCTAssertNil(pane.selectedEntry)
        XCTAssertEqual(pane.selectedRealCount, 0)
        XCTAssertEqual(pane.selectedEntryForOpen?.isParentNavigation, true)

        pane.selectAll()
        XCTAssertEqual(pane.selectedIDs.count, 3)
        XCTAssertFalse(pane.selectedIDs.contains(FileEntry.parentNavigationID))

        pane.invertSelection()
        XCTAssertTrue(pane.selectedIDs.isEmpty)
        XCTAssertFalse(pane.selectedIDs.contains(FileEntry.parentNavigationID))
    }

    func testNavigateAndGoUpSelectionErgonomics() async {
        let pane = makePane(at: tempRoot)
        await pane.load()

        await pane.navigate(to: childDir)
        XCTAssertEqual(pane.selectedIDs, [FileEntry.parentNavigationID])

        await pane.goUp()
        XCTAssertEqual(pane.currentURL, tempRoot.standardizedFileURL)
        XCTAssertEqual(pane.selectedEntry?.name, "Subfolder")
    }

    func testStartInlineRenameIgnoresParentEntry() {
        let pane = makePane(at: childDir)
        let parent = FileEntry.parentEntry(for: tempRoot)

        pane.startInlineRename(parent)
        XCTAssertNil(pane.renamingID)
        XCTAssertEqual(pane.renameText, "")
    }

    func testDeletePermanentlyRemovesRealEntriesAndIgnoresParent() async throws {
        let pane = makePane(at: childDir)
        await pane.load()

        let parent = FileEntry.parentEntry(for: tempRoot)
        await pane.deletePermanently(parent)
        XCTAssertTrue(FileManager.default.fileExists(atPath: tempRoot.path))
        XCTAssertEqual(pane.entries.count, 3)

        guard let alpha = pane.entries.first(where: { $0.name == "alpha.txt" }),
              let nested = pane.entries.first(where: { $0.name == "Nested" }) else {
            XCTFail("Expected alpha.txt and Nested entries")
            return
        }

        await pane.deletePermanently([alpha, nested])
        XCTAssertFalse(FileManager.default.fileExists(atPath: alpha.url.path))
        XCTAssertFalse(FileManager.default.fileExists(atPath: nested.url.path))
        XCTAssertEqual(pane.entries.map(\.name), ["beta.txt"])
    }

    func testDisplayedEntriesCacheUpdatesImmediately() async {
        let pane = makePane(at: childDir)
        await pane.load()

        XCTAssertEqual(pane.displayedItemCount, 3)
        pane.quickFilter = "alpha"
        XCTAssertEqual(pane.displayedItemCount, 1)
        XCTAssertEqual(pane.displayedEntries.dropFirst().map(\.name), ["alpha.txt"])

        pane.quickFilter = ""
        pane.sortDescriptors = [KeyPathComparator(\.name, order: .reverse)]
        XCTAssertEqual(pane.displayedItemCount, 3)
        XCTAssertEqual(pane.displayedEntries.first?.isParentNavigation, true)
    }

    func testSelectedEntryForOpenDoesNotFallBackToParentWhenMultipleSelected() async {
        let pane = makePane(at: childDir)
        await pane.load()

        // Selecting both `..` and a real entry should prefer the real entry, never `..`
        guard let beta = pane.entries.first(where: { $0.name == "beta.txt" }) else {
            XCTFail("Expected beta.txt")
            return
        }
        pane.selectedIDs = [FileEntry.parentNavigationID, beta.id]
        XCTAssertEqual(pane.selectedEntryForOpen?.id, beta.id)
        XCTAssertNotEqual(pane.selectedEntryForOpen?.isParentNavigation, true)

        // When only `..` is selected, opening navigates up
        pane.selectedIDs = [FileEntry.parentNavigationID]
        XCTAssertEqual(pane.selectedEntryForOpen?.isParentNavigation, true)
    }
}
