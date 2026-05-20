import XCTest
@testable import DOpus
import Foundation

final class DOpusTests: XCTestCase {
    func testListDirectoryReturnsEntries() async throws {
        let fs = FileSystemActor()
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("dopus-test-list-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let fileURL = tempDir.appendingPathComponent("a.txt")
        let subDirURL = tempDir.appendingPathComponent("folder", isDirectory: true)
        FileManager.default.createFile(atPath: fileURL.path, contents: Data("hello".utf8))
        try FileManager.default.createDirectory(at: subDirURL, withIntermediateDirectories: false)

        let entries = try await fs.listDirectory(tempDir)
        XCTAssertEqual(entries.count, 2)
        XCTAssertTrue(entries.contains { $0.url.lastPathComponent == "a.txt" })
        XCTAssertTrue(entries.contains { $0.url.lastPathComponent == "folder" && $0.isDirectory })
    }

    func testCopyItemsCopiesFilesAndReportsProgress() async throws {
        let fs = FileSystemActor()
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("dopus-test-copy-\(UUID().uuidString)", isDirectory: true)
        let src = root.appendingPathComponent("src", isDirectory: true)
        let dst = root.appendingPathComponent("dst", isDirectory: true)
        try FileManager.default.createDirectory(at: src, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: dst, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }

        let one = src.appendingPathComponent("one.txt")
        let two = src.appendingPathComponent("two.txt")
        FileManager.default.createFile(atPath: one.path, contents: Data("one".utf8))
        FileManager.default.createFile(atPath: two.path, contents: Data("two".utf8))

        let updates = await fs.copyItems([one, two], to: dst)
        var last: CopyProgress?
        for try await progress in updates {
            last = progress
        }

        let copiedOne = dst.appendingPathComponent("one.txt")
        let copiedTwo = dst.appendingPathComponent("two.txt")

        XCTAssertTrue(FileManager.default.fileExists(atPath: copiedOne.path))
        XCTAssertTrue(FileManager.default.fileExists(atPath: copiedTwo.path))
        XCTAssertEqual(last?.completedItems, 2)
        XCTAssertEqual(last?.totalItems, 2)
    }

    func testCopyItemsSameSourceAndDestinationReturnsErrorAndKeepsFile() async throws {
        let fs = FileSystemActor()
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("dopus-test-samepath-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }

        let file = root.appendingPathComponent("sample.txt")
        FileManager.default.createFile(atPath: file.path, contents: Data("sample".utf8))

        let stream = await fs.copyItems([file], to: root)

        do {
            for try await _ in stream {
            }
            XCTFail("Expected copy to fail when source and destination are identical")
        } catch {
            XCTAssertTrue(error.localizedDescription.contains("same path"))
        }

        XCTAssertTrue(FileManager.default.fileExists(atPath: file.path))
    }
}
