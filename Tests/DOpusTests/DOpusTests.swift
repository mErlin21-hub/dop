import XCTest
@testable import DOpusCore
import Foundation

final class DOpusTests: XCTestCase {

    // MARK: - listDirectory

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

    // MARK: - copy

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

        let updates = await fs.copyItems([one, two], to: dst, policy: .overwrite)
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
        XCTAssertEqual(last?.mode, .copy)
        XCTAssertEqual(last?.action, "copied")
    }

    func testCopyItemsSameSourceAndDestinationReturnsErrorAndKeepsFile() async throws {
        let fs = FileSystemActor()
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("dopus-test-samepath-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }

        let file = root.appendingPathComponent("sample.txt")
        FileManager.default.createFile(atPath: file.path, contents: Data("sample".utf8))

        let stream = await fs.copyItems([file], to: root, policy: .overwrite)

        do {
            for try await _ in stream {
            }
            XCTFail("Expected copy to fail when source and destination are identical")
        } catch {
            XCTAssertTrue(error.localizedDescription.contains("same path"))
        }

        XCTAssertTrue(FileManager.default.fileExists(atPath: file.path))
    }

    func testCopyOverwriteReplacesDestinationContent() async throws {
        let fs = FileSystemActor()
        let (root, src, dst) = try makeSourceAndDestinationRoot(prefix: "overwrite")
        defer { try? FileManager.default.removeItem(at: root) }

        let srcFile = src.appendingPathComponent("file.txt")
        let dstFile = dst.appendingPathComponent("file.txt")
        FileManager.default.createFile(atPath: srcFile.path, contents: Data("new".utf8))
        FileManager.default.createFile(atPath: dstFile.path, contents: Data("old".utf8))

        let stream = await fs.copyItems([srcFile], to: dst, policy: .overwrite)
        for try await _ in stream { }

        let copied = try Data(contentsOf: dstFile)
        XCTAssertEqual(String(data: copied, encoding: .utf8), "new")
    }

    func testCopySkipKeepsExistingDestinationContent() async throws {
        let fs = FileSystemActor()
        let (root, src, dst) = try makeSourceAndDestinationRoot(prefix: "skip")
        defer { try? FileManager.default.removeItem(at: root) }

        let srcFile = src.appendingPathComponent("file.txt")
        let dstFile = dst.appendingPathComponent("file.txt")
        FileManager.default.createFile(atPath: srcFile.path, contents: Data("new".utf8))
        FileManager.default.createFile(atPath: dstFile.path, contents: Data("old".utf8))

        var last: CopyProgress?
        let stream = await fs.copyItems([srcFile], to: dst, policy: .skip)
        for try await update in stream { last = update }

        let kept = try Data(contentsOf: dstFile)
        XCTAssertEqual(String(data: kept, encoding: .utf8), "old")
        XCTAssertEqual(last?.action, "skipped")
    }

    func testCopyRenameCreatesUniqueDestinationFile() async throws {
        let fs = FileSystemActor()
        let (root, src, dst) = try makeSourceAndDestinationRoot(prefix: "rename")
        defer { try? FileManager.default.removeItem(at: root) }

        let srcFile = src.appendingPathComponent("file.txt")
        let dstFile = dst.appendingPathComponent("file.txt")
        FileManager.default.createFile(atPath: srcFile.path, contents: Data("new".utf8))
        FileManager.default.createFile(atPath: dstFile.path, contents: Data("old".utf8))

        let stream = await fs.copyItems([srcFile], to: dst, policy: .rename)
        for try await _ in stream { }

        let renamedFile = dst.appendingPathComponent("file (1).txt")
        XCTAssertTrue(FileManager.default.fileExists(atPath: dstFile.path))
        XCTAssertTrue(FileManager.default.fileExists(atPath: renamedFile.path))
    }

    // MARK: - move

    func testMoveItemsMovesFileAndReportsMode() async throws {
        let fs = FileSystemActor()
        let (root, src, dst) = try makeSourceAndDestinationRoot(prefix: "move")
        defer { try? FileManager.default.removeItem(at: root) }

        let srcFile = src.appendingPathComponent("file.txt")
        FileManager.default.createFile(atPath: srcFile.path, contents: Data("payload".utf8))

        var last: CopyProgress?
        let stream = await fs.moveItems([srcFile], to: dst, policy: .overwrite)
        for try await update in stream { last = update }

        let movedFile = dst.appendingPathComponent("file.txt")
        XCTAssertTrue(FileManager.default.fileExists(atPath: movedFile.path))
        XCTAssertFalse(FileManager.default.fileExists(atPath: srcFile.path))
        XCTAssertEqual(last?.mode, .move)
        XCTAssertEqual(last?.action, "moved")
    }

    // MARK: - destinationInsideSource guard (v0.1.2)

    func testCopyDestinationInsideSourceThrows() async throws {
        let fs = FileSystemActor()
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("dopus-test-inside-\(UUID().uuidString)", isDirectory: true)
        let sub = root.appendingPathComponent("sub", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: sub, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }

        // Attempt to copy root into one of its own subdirectories
        let stream = await fs.copyItems([root], to: sub, policy: .overwrite)
        do {
            for try await _ in stream { }
            XCTFail("Expected destinationInsideSource error")
        } catch {
            XCTAssertTrue(
                error.localizedDescription.lowercased().contains("subfolder") ||
                error.localizedDescription.lowercased().contains("inside"),
                "Unexpected error: \(error.localizedDescription)"
            )
        }
    }

    func testCopyDestinationEqualToSourceThrows() async throws {
        let fs = FileSystemActor()
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("dopus-test-selfdst-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }

        // destination == source directory itself
        let stream = await fs.copyItems([root], to: root, policy: .overwrite)
        do {
            for try await _ in stream { }
            XCTFail("Expected error when destination == source")
        } catch {
            // Either destinationInsideSource or sameSourceAndDestination is acceptable
            XCTAssertFalse(error.localizedDescription.isEmpty)
        }
    }

    // MARK: - conflicts detection

    func testConflictsDetectsExistingFiles() async throws {
        let fs = FileSystemActor()
        let (root, src, dst) = try makeSourceAndDestinationRoot(prefix: "conflicts")
        defer { try? FileManager.default.removeItem(at: root) }

        let srcA = src.appendingPathComponent("a.txt")
        let srcB = src.appendingPathComponent("b.txt")
        let dstA = dst.appendingPathComponent("a.txt")
        FileManager.default.createFile(atPath: srcA.path, contents: nil)
        FileManager.default.createFile(atPath: srcB.path, contents: nil)
        FileManager.default.createFile(atPath: dstA.path, contents: nil) // only a.txt conflicts

        let conflicting = await fs.conflicts([srcA, srcB], in: dst)
        XCTAssertEqual(conflicting.count, 1)
        XCTAssertEqual(conflicting.first?.lastPathComponent, "a.txt")
    }

    func testConflictsReturnsEmptyWhenNoneExist() async throws {
        let fs = FileSystemActor()
        let (root, src, dst) = try makeSourceAndDestinationRoot(prefix: "no-conflicts")
        defer { try? FileManager.default.removeItem(at: root) }

        let srcFile = src.appendingPathComponent("unique.txt")
        FileManager.default.createFile(atPath: srcFile.path, contents: nil)

        let conflicting = await fs.conflicts([srcFile], in: dst)
        XCTAssertTrue(conflicting.isEmpty)
    }

    // MARK: - rename

    func testRenameFileSucceeds() async throws {
        let fs = FileSystemActor()
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("dopus-test-rename-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }

        let original = root.appendingPathComponent("original.txt")
        FileManager.default.createFile(atPath: original.path, contents: Data("hi".utf8))

        let renamed = try await fs.rename(original, to: "renamed.txt")
        XCTAssertEqual(renamed.lastPathComponent, "renamed.txt")
        XCTAssertTrue(FileManager.default.fileExists(atPath: renamed.path))
        XCTAssertFalse(FileManager.default.fileExists(atPath: original.path))
    }

    // MARK: - duplicate

    func testDuplicateCreatesUniqueCopy() async throws {
        let fs = FileSystemActor()
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("dopus-test-dup-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }

        let file = root.appendingPathComponent("notes.txt")
        FileManager.default.createFile(atPath: file.path, contents: Data("a".utf8))

        let dup = try await fs.duplicate(file)
        XCTAssertNotEqual(dup.path, file.path)
        XCTAssertTrue(FileManager.default.fileExists(atPath: dup.path))
        XCTAssertTrue(dup.lastPathComponent.contains("copy"), "Expected 'copy' in name, got: \(dup.lastPathComponent)")
    }

    func testDuplicateTwiceCreatesUniqueNames() async throws {
        let fs = FileSystemActor()
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("dopus-test-dup2-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }

        let file = root.appendingPathComponent("doc.txt")
        FileManager.default.createFile(atPath: file.path, contents: Data("x".utf8))

        let dup1 = try await fs.duplicate(file)
        let dup2 = try await fs.duplicate(file)
        XCTAssertNotEqual(dup1.path, dup2.path)
    }

    // MARK: - createDirectory

    func testCreateDirectorySucceeds() async throws {
        let fs = FileSystemActor()
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("dopus-test-mkdir-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }

        let newDir = root.appendingPathComponent("NewFolder")
        try await fs.createDirectory(at: newDir)

        var isDir: ObjCBool = false
        XCTAssertTrue(FileManager.default.fileExists(atPath: newDir.path, isDirectory: &isDir))
        XCTAssertTrue(isDir.boolValue)
    }

    // MARK: - CopyProgress.fraction

    func testCopyProgressFractionCalculation() {
        let half = CopyProgress(completedItems: 1, totalItems: 2, currentName: "a", mode: .copy, action: "copied")
        XCTAssertEqual(half.fraction, 0.5)

        let full = CopyProgress(completedItems: 3, totalItems: 3, currentName: "c", mode: .copy, action: "copied")
        XCTAssertEqual(full.fraction, 1.0)

        let zero = CopyProgress(completedItems: 0, totalItems: 0, currentName: "", mode: .copy, action: "")
        XCTAssertEqual(zero.fraction, 0.0)
    }

    // MARK: - FileOperation.State.isTerminal

    func testFileOperationStateIsTerminal() {
        XCTAssertFalse(FileOperation.State.queued.isTerminal)
        XCTAssertFalse(FileOperation.State.running.isTerminal)
        XCTAssertTrue(FileOperation.State.completed.isTerminal)
        XCTAssertTrue(FileOperation.State.failed("err").isTerminal)
        XCTAssertTrue(FileOperation.State.cancelled.isTerminal)
    }

    // MARK: - OperationsQueue

    @MainActor func testOperationsQueueAddAndIsEmpty() {
        let queue = OperationsQueue()
        XCTAssertTrue(queue.isEmpty)

        var op = FileOperation(kind: .copy, description: "test")
        op.state = .running
        queue.add(op)

        XCTAssertFalse(queue.isEmpty)
        XCTAssertTrue(queue.hasRunning)
    }

    @MainActor func testOperationsQueueDismissRemovesOp() {
        let queue = OperationsQueue()
        var op = FileOperation(kind: .copy, description: "test")
        op.state = .completed
        queue.add(op)
        XCTAssertFalse(queue.isEmpty)

        queue.dismiss(id: op.id)
        XCTAssertTrue(queue.isEmpty)
    }

    @MainActor func testOperationsQueueDismissDoneLeavesRunning() {
        let queue = OperationsQueue()
        var running = FileOperation(kind: .copy, description: "running")
        running.state = .running
        var done = FileOperation(kind: .move, description: "done")
        done.state = .completed

        queue.add(running)
        queue.add(done)
        queue.dismissDone()

        XCTAssertEqual(queue.operations.count, 1)
        XCTAssertEqual(queue.operations.first?.id, running.id)
    }

    @MainActor func testOperationsQueueCancelSetsStateCancelled() {
        let queue = OperationsQueue()
        var op = FileOperation(kind: .copy, description: "test")
        op.state = .running
        queue.add(op)

        let task = Task<Void, Never> { try? await Task.sleep(for: .seconds(60)) }
        queue.register(id: op.id, task: task)
        queue.cancel(id: op.id)

        if case .cancelled = queue.operations.first?.state {
            // expected
        } else {
            XCTFail("Expected .cancelled state after cancel(id:)")
        }
    }

    @MainActor func testOperationsQueueQueuedCount() {
        let queue = OperationsQueue()
        var q1 = FileOperation(kind: .copy, description: "q1"); q1.state = .queued
        var q2 = FileOperation(kind: .move, description: "q2"); q2.state = .queued
        var r1 = FileOperation(kind: .copy, description: "r1"); r1.state = .running

        queue.add(q1); queue.add(q2); queue.add(r1)
        XCTAssertEqual(queue.queuedCount, 2)
        XCTAssertEqual(queue.firstRunning?.id, r1.id)
    }

    // MARK: - Helpers

    private func makeSourceAndDestinationRoot(prefix: String) throws -> (URL, URL, URL) {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("dopus-test-\(prefix)-\(UUID().uuidString)", isDirectory: true)
        let src = root.appendingPathComponent("src", isDirectory: true)
        let dst = root.appendingPathComponent("dst", isDirectory: true)
        try FileManager.default.createDirectory(at: src, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: dst, withIntermediateDirectories: true)
        return (root, src, dst)
    }
}
