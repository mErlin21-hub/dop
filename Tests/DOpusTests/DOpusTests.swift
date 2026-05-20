import Testing
@testable import DOpus
import Foundation

@Test func listDirectoryReturnsEntries() async throws {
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
    #expect(entries.count == 2)
    #expect(entries.contains { $0.url.lastPathComponent == "a.txt" })
    #expect(entries.contains { $0.url.lastPathComponent == "folder" && $0.isDirectory })
}

@Test func copyItemsCopiesFilesAndReportsProgress() async throws {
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

    #expect(FileManager.default.fileExists(atPath: copiedOne.path))
    #expect(FileManager.default.fileExists(atPath: copiedTwo.path))
    #expect(last?.completedItems == 2)
    #expect(last?.totalItems == 2)
}
