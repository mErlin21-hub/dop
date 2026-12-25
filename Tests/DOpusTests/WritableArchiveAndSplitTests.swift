import XCTest
@testable import DOpusCore
import Foundation

final class WritableArchiveAndSplitTests: XCTestCase {

    private func makeTempDir(_ prefix: String) throws -> URL {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("dopus-phasec-\(prefix)-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    // MARK: - Writable ZIP archives

    func testZipAddCreateFolderRenameAndRemoveEntries() async throws {
        let actor = ArchiveActor()
        let root = try makeTempDir("zip-mutate")
        defer { try? FileManager.default.removeItem(at: root) }

        let seedFile = root.appendingPathComponent("seed.txt")
        try Data("seed content".utf8).write(to: seedFile)
        let zipURL = root.appendingPathComponent("mutable.zip")
        try await actor.create(at: zipURL, format: .zip, from: [seedFile])

        // createFolder
        try await actor.createFolder("docs/notes", in: zipURL)
        var entries = try await actor.list(zipURL)
        XCTAssertTrue(entries.contains { $0.id == "docs/" && $0.isDirectory })
        XCTAssertTrue(entries.contains { $0.id == "docs/notes/" && $0.isDirectory })

        // addEntries inside subpath
        let addedFile = root.appendingPathComponent("readme.txt")
        try Data("hello phase c".utf8).write(to: addedFile)
        try await actor.addEntries([addedFile], to: zipURL, inside: "docs/notes")

        entries = try await actor.list(zipURL)
        XCTAssertTrue(entries.contains { $0.id == "docs/notes/readme.txt" })

        // renameEntry (file)
        try await actor.renameEntry("docs/notes/readme.txt", to: "guide.txt", in: zipURL)
        entries = try await actor.list(zipURL)
        XCTAssertFalse(entries.contains { $0.id == "docs/notes/readme.txt" })
        XCTAssertTrue(entries.contains { $0.id == "docs/notes/guide.txt" })

        // renameEntry (folder with descendant)
        try await actor.renameEntry("docs/notes", to: "manuals", in: zipURL)
        entries = try await actor.list(zipURL)
        XCTAssertFalse(entries.contains { $0.id.hasPrefix("docs/notes/") })
        XCTAssertTrue(entries.contains { $0.id == "docs/manuals/" && $0.isDirectory })
        XCTAssertTrue(entries.contains { $0.id == "docs/manuals/guide.txt" })

        // Extract and verify integrity of renamed & original files
        let outDir = root.appendingPathComponent("out", isDirectory: true)
        try await actor.extract([], from: zipURL, to: outDir)
        let extractedGuide = outDir.appendingPathComponent("docs/manuals/guide.txt")
        let extractedSeed = outDir.appendingPathComponent("seed.txt")
        XCTAssertEqual(try String(contentsOf: extractedGuide, encoding: .utf8), "hello phase c")
        XCTAssertEqual(try String(contentsOf: extractedSeed, encoding: .utf8), "seed content")

        // removeEntries (folder + descendants)
        try await actor.removeEntries(["docs/manuals"], from: zipURL)
        entries = try await actor.list(zipURL)
        XCTAssertFalse(entries.contains { $0.id.hasPrefix("docs/manuals") })
        XCTAssertTrue(entries.contains { $0.id == "seed.txt" })
    }

    func testZipMutationRejectsNonZipFormat() async throws {
        let actor = ArchiveActor()
        let root = try makeTempDir("non-zip")
        defer { try? FileManager.default.removeItem(at: root) }

        let tarURL = root.appendingPathComponent("sample.tar.gz")
        try Data("fake".utf8).write(to: tarURL)
        let srcFile = root.appendingPathComponent("a.txt")
        try Data("a".utf8).write(to: srcFile)

        do {
            try await actor.addEntries([srcFile], to: tarURL)
            XCTFail("Expected unsupportedFormat for .tar.gz addEntries")
        } catch let error as ArchiveError {
            guard case .unsupportedFormat = error else {
                XCTFail("Unexpected error: \(error)")
                return
            }
        }

        do {
            try await actor.createFolder("sub", in: tarURL)
            XCTFail("Expected unsupportedFormat for .tar.gz createFolder")
        } catch let error as ArchiveError {
            guard case .unsupportedFormat = error else {
                XCTFail("Unexpected error: \(error)")
                return
            }
        }

        do {
            try await actor.renameEntry("a.txt", to: "b.txt", in: tarURL)
            XCTFail("Expected unsupportedFormat for .tar.gz renameEntry")
        } catch let error as ArchiveError {
            guard case .unsupportedFormat = error else {
                XCTFail("Unexpected error: \(error)")
                return
            }
        }

        do {
            try await actor.removeEntries(["a.txt"], from: tarURL)
            XCTFail("Expected unsupportedFormat for .tar.gz removeEntries")
        } catch let error as ArchiveError {
            guard case .unsupportedFormat = error else {
                XCTFail("Unexpected error: \(error)")
                return
            }
        }
    }

    func testZipMutationRejectsZipSlipPathsAndPreservesOriginal() async throws {
        let actor = ArchiveActor()
        let root = try makeTempDir("zip-slip")
        defer { try? FileManager.default.removeItem(at: root) }

        let goodFile = root.appendingPathComponent("good.txt")
        try Data("safe".utf8).write(to: goodFile)
        let zipURL = root.appendingPathComponent("safe.zip")
        try await actor.create(at: zipURL, format: .zip, from: [goodFile])
        let originalBytes = try Data(contentsOf: zipURL)

        let unsafePaths = ["../escape", "/abs/path", "foo:bar", "a/../../b"]
        for badPath in unsafePaths {
            do {
                try await actor.createFolder(badPath, in: zipURL)
                XCTFail("Expected error for unsafe folder path: \(badPath)")
            } catch is ArchiveError {
                // expected
            }

            do {
                try await actor.addEntries([goodFile], to: zipURL, inside: badPath)
                XCTFail("Expected error for unsafe subpath: \(badPath)")
            } catch is ArchiveError {
                // expected
            }

            do {
                try await actor.removeEntries([badPath], from: zipURL)
                XCTFail("Expected error for unsafe remove path: \(badPath)")
            } catch is ArchiveError {
                // expected
            }
        }

        do {
            try await actor.renameEntry("good.txt", to: "a/b", in: zipURL)
            XCTFail("Expected error for slash in newName")
        } catch is ArchiveError {
            // expected
        }

        // Original archive must remain byte-for-byte intact.
        XCTAssertEqual(try Data(contentsOf: zipURL), originalBytes)
    }

    func testExtractEntryToTempNestedZip() async throws {
        let actor = ArchiveActor()
        let root = try makeTempDir("nested-zip")
        defer { try? FileManager.default.removeItem(at: root) }

        // Build inner.zip
        let innerFile = root.appendingPathComponent("secret.txt")
        try Data("nested payload".utf8).write(to: innerFile)
        let innerZip = root.appendingPathComponent("inner.zip")
        try await actor.create(at: innerZip, format: .zip, from: [innerFile])

        // Build outer.zip containing inner.zip
        let outerZip = root.appendingPathComponent("outer.zip")
        try await actor.create(at: outerZip, format: .zip, from: [innerZip])

        let outerEntries = try await actor.list(outerZip)
        let innerEntry = try XCTUnwrap(outerEntries.first { $0.name == "inner.zip" })

        let tempInnerURL = try await actor.extractEntryToTemp(innerEntry, from: outerZip)
        defer { try? FileManager.default.removeItem(at: tempInnerURL.deletingLastPathComponent()) }

        XCTAssertTrue(tempInnerURL.path.contains("DOpusNestedArchives"))
        XCTAssertTrue(FileManager.default.fileExists(atPath: tempInnerURL.path))

        let innerEntries = try await actor.list(tempInnerURL)
        XCTAssertEqual(innerEntries.map(\.name), ["secret.txt"])

        let outDir = root.appendingPathComponent("nested-out", isDirectory: true)
        try await actor.extract(innerEntries, from: tempInnerURL, to: outDir)
        let extracted = outDir.appendingPathComponent("secret.txt")
        XCTAssertEqual(try String(contentsOf: extracted, encoding: .utf8), "nested payload")
    }

    // MARK: - FileSystemActor TransferOptions

    func testCopyItemsWithVerifyChecksumSucceeds() async throws {
        let actor = FileSystemActor()
        let root = try makeTempDir("transfer-verify")
        defer { try? FileManager.default.removeItem(at: root) }

        let srcDir = root.appendingPathComponent("src", isDirectory: true)
        let dstDir = root.appendingPathComponent("dst", isDirectory: true)
        try FileManager.default.createDirectory(at: srcDir, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: dstDir, withIntermediateDirectories: true)

        let payload = Data((0..<(256 * 1024)).map { UInt8($0 % 251) })
        let srcFile = srcDir.appendingPathComponent("data.bin")
        try payload.write(to: srcFile)

        let stream = await actor.copyItems(
            [srcFile],
            to: dstDir,
            policy: .overwrite,
            options: TransferOptions(verifyChecksum: true)
        )
        for try await _ in stream {}

        let dstFile = dstDir.appendingPathComponent("data.bin")
        XCTAssertEqual(try Data(contentsOf: dstFile), payload)
        let srcHash = try await FileInspectorService.sha256(for: srcFile)
        let dstHash = try await FileInspectorService.sha256(for: dstFile)
        XCTAssertEqual(srcHash, dstHash)
    }

    // MARK: - OperationsQueue sequential FIFO

    @MainActor
    func testOperationsQueueSequentialFIFOOrdering() async {
        let queue = OperationsQueue()
        queue.sequentialQueueEnabled = true

        actor OrderLog {
            var events: [String] = []
            func record(_ event: String) { events.append(event) }
            func all() -> [String] { events }
        }
        let log = OrderLog()
        let expectation = expectation(description: "all sequential jobs completed")
        expectation.expectedFulfillmentCount = 3

        for index in 1...3 {
            let op = FileOperation(kind: .copy, description: "job-\(index)")
            queue.enqueue(operation: op) { id in
                await log.record("start-\(index)")
                let delayMs = index == 1 ? 60 : (index == 2 ? 30 : 10)
                try? await Task.sleep(for: .milliseconds(delayMs))
                await log.record("end-\(index)")
                await MainActor.run {
                    queue.update(id: id) {
                        $0.state = .completed
                        $0.progress = 1.0
                        $0.completedAt = Date()
                    }
                    expectation.fulfill()
                }
            }
        }

        await fulfillment(of: [expectation], timeout: 5.0)
        let events = await log.all()
        XCTAssertEqual(events, ["start-1", "end-1", "start-2", "end-2", "start-3", "end-3"])
    }

    // MARK: - FileSplitService

    func testFileSplitAndCombineRoundTripAndProgress() async throws {
        let root = try makeTempDir("split-combine")
        defer { try? FileManager.default.removeItem(at: root) }

        let srcFile = root.appendingPathComponent("archive.bin")
        let payload = Data((0..<(100_000)).map { UInt8(($0 * 37) % 256) })
        try payload.write(to: srcFile)

        let partsDir = root.appendingPathComponent("parts", isDirectory: true)
        let restoredDir = root.appendingPathComponent("restored", isDirectory: true)

        actor ProgressBox {
            var values: [Double] = []
            func add(_ v: Double) { values.append(v) }
            func all() -> [Double] { values }
        }
        let splitProgress = ProgressBox()

        let result = try await FileSplitService.split(
            fileURL: srcFile,
            into: partsDir,
            partSizeBytes: 30_000
        ) { value in
            Task { await splitProgress.add(value) }
        }

        XCTAssertEqual(result.partURLs.count, 4)
        XCTAssertEqual(result.partURLs.map(\.lastPathComponent), [
            "archive.bin.001",
            "archive.bin.002",
            "archive.bin.003",
            "archive.bin.004"
        ])
        XCTAssertEqual(result.totalBytes, Int64(payload.count))
        XCTAssertTrue(FileManager.default.fileExists(atPath: result.manifestURL.path))

        let expectedHash = try await FileInspectorService.sha256(for: srcFile)
        XCTAssertEqual(result.sha256, expectedHash)
        let manifestText = try String(contentsOf: result.manifestURL, encoding: .utf8)
        XCTAssertTrue(manifestText.hasPrefix("\(expectedHash)  archive.bin"))

        let combineProgress = ProgressBox()
        let combinedURL = try await FileSplitService.combine(
            firstPartURL: result.partURLs[0],
            to: restoredDir,
            verifyManifest: true
        ) { value in
            Task { await combineProgress.add(value) }
        }

        XCTAssertEqual(combinedURL.lastPathComponent, "archive.bin")
        XCTAssertEqual(try Data(contentsOf: combinedURL), payload)

        // Allow progress recording tasks to flush
        try? await Task.sleep(for: .milliseconds(20))
        let splitValues = await splitProgress.all()
        let combineValues = await combineProgress.all()
        XCTAssertFalse(splitValues.isEmpty)
        XCTAssertTrue(splitValues.contains { $0 >= 1.0 })
        XCTAssertFalse(combineValues.isEmpty)
        XCTAssertTrue(combineValues.contains { $0 >= 1.0 })
    }

    func testFileCombineRejectsCorruptedPart() async throws {
        let root = try makeTempDir("split-corrupt")
        defer { try? FileManager.default.removeItem(at: root) }

        let srcFile = root.appendingPathComponent("payload.dat")
        let payload = Data((0..<(40_000)).map { UInt8($0 % 253) })
        try payload.write(to: srcFile)

        let partsDir = root.appendingPathComponent("parts", isDirectory: true)
        let restoredDir = root.appendingPathComponent("restored", isDirectory: true)

        let result = try await FileSplitService.split(
            fileURL: srcFile,
            into: partsDir,
            partSizeBytes: 15_000
        )

        // Corrupt a single byte in part 2.
        var part2Data = try Data(contentsOf: result.partURLs[1])
        part2Data[0] ^= 0xFF
        try part2Data.write(to: result.partURLs[1])

        do {
            _ = try await FileSplitService.combine(
                firstPartURL: result.partURLs[0],
                to: restoredDir,
                verifyManifest: true
            )
            XCTFail("Expected FileSplitError.checksumMismatch for corrupted part")
        } catch let error as FileSplitError {
            guard case .checksumMismatch = error else {
                XCTFail("Unexpected FileSplitError: \(error)")
                return
            }
        }

        // Restored file must NOT have been committed.
        let restoredFile = restoredDir.appendingPathComponent("payload.dat")
        XCTAssertFalse(FileManager.default.fileExists(atPath: restoredFile.path))
    }
}
