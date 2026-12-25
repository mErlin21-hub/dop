import Foundation
import XCTest
@testable import DOpusCore

final class HiddenFilesAndTagsTests: XCTestCase {

    private func makeTempDir() throws -> URL {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("DOpusHiddenTagsTests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    func testListDirectoryRespectsIncludeHiddenFlag() async throws {
        let dir = try makeTempDir()
        defer { try? FileManager.default.removeItem(at: dir) }

        try Data("v".utf8).write(to: dir.appendingPathComponent("visible.txt"))
        try Data("h".utf8).write(to: dir.appendingPathComponent(".hidden"))

        let fs = FileSystemActor()
        let withoutHidden = try await fs.listDirectory(dir, includeHidden: false)
        XCTAssertEqual(withoutHidden.map(\.name), ["visible.txt"])

        let withHidden = try await fs.listDirectory(dir, includeHidden: true)
        XCTAssertEqual(withHidden.map(\.name).sorted(), [".hidden", "visible.txt"])
    }

    #if os(macOS)
    @MainActor
    func testSetToggleAndClearFinderTags() async throws {
        let dir = try makeTempDir()
        defer { try? FileManager.default.removeItem(at: dir) }

        let fileURL = dir.appendingPathComponent("tagged.txt")
        try Data("hello".utf8).write(to: fileURL)

        let fs = FileSystemActor()
        try await fs.setTags(["Red", "Blue"], on: fileURL)
        let listed = try await fs.listDirectory(dir)
        XCTAssertEqual(listed.first?.tags, ["Red", "Blue"])

        let pane = PaneViewModel(initialPath: dir.path, fileSystem: fs)
        await pane.load()
        guard let entry = pane.entries.first else {
            return XCTFail("Expected tagged.txt entry")
        }

        await pane.toggleTag("Red", on: [entry])
        XCTAssertEqual(pane.entries.first?.tags, ["Blue"])

        await pane.clearTags(on: pane.entries)
        XCTAssertTrue(pane.entries.first?.tags.isEmpty == true)
        pane.cleanup()
    }
    #endif
}
