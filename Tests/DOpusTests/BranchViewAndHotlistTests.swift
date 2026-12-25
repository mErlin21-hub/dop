import Foundation
import XCTest
@testable import DOpusCore

final class BranchViewAndHotlistTests: XCTestCase {

    private func makeTempDir() throws -> URL {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("DOpusPhaseA-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    func testListFilesRecursivelyRespectsHiddenAndLimit() async throws {
        let root = try makeTempDir()
        defer { try? FileManager.default.removeItem(at: root) }

        let sub = root.appendingPathComponent("sub/deep", isDirectory: true)
        try FileManager.default.createDirectory(at: sub, withIntermediateDirectories: true)
        try Data("a".utf8).write(to: root.appendingPathComponent("top.txt"))
        try Data("b".utf8).write(to: root.appendingPathComponent("sub/mid.txt"))
        try Data("c".utf8).write(to: sub.appendingPathComponent("leaf.txt"))
        try Data("h".utf8).write(to: sub.appendingPathComponent(".secret"))

        let fs = FileSystemActor()
        let visible = try await fs.listFilesRecursively(in: root, includeHidden: false)
        XCTAssertFalse(visible.truncated)
        XCTAssertEqual(Set(visible.entries.map(\.name)), ["top.txt", "mid.txt", "leaf.txt"])
        XCTAssertTrue(visible.entries.allSatisfy { !$0.isDirectory })

        let withHidden = try await fs.listFilesRecursively(in: root, includeHidden: true)
        XCTAssertEqual(Set(withHidden.entries.map(\.name)), ["top.txt", "mid.txt", "leaf.txt", ".secret"])

        let capped = try await fs.listFilesRecursively(in: root, includeHidden: false, maxItems: 2)
        XCTAssertTrue(capped.truncated)
        XCTAssertEqual(capped.entries.count, 2)
    }

    @MainActor
    func testBranchViewRelativeSubpathAndExit() async throws {
        let root = try makeTempDir()
        defer { try? FileManager.default.removeItem(at: root) }

        let nested = root.appendingPathComponent("a/b", isDirectory: true)
        try FileManager.default.createDirectory(at: nested, withIntermediateDirectories: true)
        let topFile = root.appendingPathComponent("root.txt")
        let deepFile = nested.appendingPathComponent("deep.txt")
        try Data("r".utf8).write(to: topFile)
        try Data("d".utf8).write(to: deepFile)

        let pane = PaneViewModel(initialPath: root.path, fileSystem: FileSystemActor(), restoreSavedPath: false)
        await pane.load()
        await pane.enterBranchView()

        XCTAssertTrue(pane.isVirtualListing)
        XCTAssertEqual(Set(pane.entries.map(\.name)), ["root.txt", "deep.txt"])

        let deepEntry = try XCTUnwrap(pane.entries.first(where: { $0.name == "deep.txt" }))
        let topEntry = try XCTUnwrap(pane.entries.first(where: { $0.name == "root.txt" }))
        XCTAssertEqual(pane.relativeSubpath(for: deepEntry), "a/b")
        XCTAssertNil(pane.relativeSubpath(for: topEntry))

        await pane.goUp()
        XCTAssertFalse(pane.isVirtualListing)
        XCTAssertEqual(pane.currentURL, root.standardizedFileURL)
        pane.cleanup()
    }

    @MainActor
    func testFeedSearchResultsDedupsAndPrunesDeletedFilesOnLoad() async throws {
        let root = try makeTempDir()
        defer { try? FileManager.default.removeItem(at: root) }

        let f1 = root.appendingPathComponent("one.txt")
        let f2 = root.appendingPathComponent("two.txt")
        try Data("1".utf8).write(to: f1)
        try Data("2".utf8).write(to: f2)

        let e1 = FileEntry(url: f1, isDirectory: false, size: 1, modificationDate: nil)
        let e2 = FileEntry(url: f2, isDirectory: false, size: 1, modificationDate: nil)

        let pane = PaneViewModel(initialPath: root.path, fileSystem: FileSystemActor(), restoreSavedPath: false)
        pane.feedSearchResults([e1, e1, e2], query: "txt", baseDirectory: root)
        XCTAssertEqual(pane.entries.count, 2)
        XCTAssertTrue(pane.isVirtualListing)

        try FileManager.default.removeItem(at: f1)
        await pane.load()
        XCTAssertTrue(pane.isVirtualListing)
        XCTAssertEqual(pane.entries.map(\.name), ["two.txt"])
        pane.cleanup()
    }

    @MainActor
    func testRecentFoldersStoreMRUDedupAndCap() {
        let suiteName = "DOpusRecentFoldersTests.\(UUID().uuidString)"
        let ud = UserDefaults(suiteName: suiteName)!
        defer { ud.removePersistentDomain(forName: suiteName) }

        let store = RecentFoldersStore(userDefaults: ud)
        for i in 0..<25 {
            store.record(path: "/tmp/folder-\(i)")
        }
        XCTAssertEqual(store.paths.count, RecentFoldersStore.maxEntries)
        XCTAssertEqual(store.paths.first, "/tmp/folder-24")

        store.record(path: "/tmp/folder-10")
        XCTAssertEqual(store.paths.first, "/tmp/folder-10")
        XCTAssertEqual(store.paths.filter { $0 == "/tmp/folder-10" }.count, 1)

        store.clear()
        XCTAssertTrue(store.paths.isEmpty)
    }

    func testSyncedSettingsShowCommandBarRoundTrip() throws {
        var settings = SyncedSettings()
        XCTAssertFalse(settings.showCommandBar)
        settings.showCommandBar = true
        let data = try JSONEncoder().encode(settings)
        let decoded = try JSONDecoder().decode(SyncedSettings.self, from: data)
        XCTAssertTrue(decoded.showCommandBar)

        // Legacy payload without showCommandBar defaults cleanly to false
        let legacyDecoded = try JSONDecoder().decode(SyncedSettings.self, from: Data("{}".utf8))
        XCTAssertFalse(legacyDecoded.showCommandBar)
    }
}
