import XCTest
@testable import DOpusCore
import Foundation

final class ArchiveActorTests: XCTestCase {

    private func makeTempDir(_ prefix: String) throws -> URL {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("dopus-archive-\(prefix)-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    // MARK: - ZIP round trip (create -> list -> extract)

    func testCreateListAndExtractZip() async throws {
        let actor = ArchiveActor()
        let root = try makeTempDir("roundtrip")
        defer { try? FileManager.default.removeItem(at: root) }

        // Build a source folder with a file inside.
        let sourceFolder = root.appendingPathComponent("payload", isDirectory: true)
        try FileManager.default.createDirectory(at: sourceFolder, withIntermediateDirectories: true)
        let sourceFile = sourceFolder.appendingPathComponent("hello.txt")
        FileManager.default.createFile(atPath: sourceFile.path, contents: Data("hello world".utf8))

        // Create the archive.
        let archiveURL = root.appendingPathComponent("payload.zip")
        try await actor.create(at: archiveURL, format: .zip, from: [sourceFolder])
        XCTAssertTrue(FileManager.default.fileExists(atPath: archiveURL.path))

        // List its entries.
        let entries = try await actor.list(archiveURL)
        XCTAssertTrue(
            entries.contains { $0.name == "hello.txt" },
            "Expected hello.txt in archive listing, got: \(entries.map(\.name))"
        )

        // Extract to a fresh destination.
        let destination = root.appendingPathComponent("out", isDirectory: true)
        try await actor.extract(entries, from: archiveURL, to: destination)

        let extractedFile = destination
            .appendingPathComponent("payload")
            .appendingPathComponent("hello.txt")
        XCTAssertTrue(FileManager.default.fileExists(atPath: extractedFile.path))
        let contents = try Data(contentsOf: extractedFile)
        XCTAssertEqual(String(data: contents, encoding: .utf8), "hello world")
    }

    // MARK: - Unsupported formats

    func testCreateUnsupportedFormatThrows() async throws {
        let actor = ArchiveActor()
        let root = try makeTempDir("unsupported")
        defer { try? FileManager.default.removeItem(at: root) }

        let file = root.appendingPathComponent("a.txt")
        FileManager.default.createFile(atPath: file.path, contents: Data("x".utf8))
        let archiveURL = root.appendingPathComponent("out.7z")

        do {
            try await actor.create(at: archiveURL, format: .sevenZ, from: [file])
            XCTFail("Expected unsupportedFormat error for .7z creation")
        } catch let error as ArchiveError {
            if case .unsupportedFormat = error { /* expected */ } else {
                XCTFail("Unexpected ArchiveError: \(error)")
            }
        }
    }

    func testListUnknownExtensionThrows() async throws {
        let actor = ArchiveActor()
        let root = try makeTempDir("unknownext")
        defer { try? FileManager.default.removeItem(at: root) }

        let bogus = root.appendingPathComponent("data.bogus")
        FileManager.default.createFile(atPath: bogus.path, contents: Data("x".utf8))

        do {
            _ = try await actor.list(bogus)
            XCTFail("Expected unsupportedFormat error for unknown extension")
        } catch let error as ArchiveError {
            if case .unsupportedFormat = error { /* expected */ } else {
                XCTFail("Unexpected ArchiveError: \(error)")
            }
        }
    }

    func testMultiSourceZipWithSpacesAndSelectiveExtraction() async throws {
        let actor = ArchiveActor()
        let root = try makeTempDir("multispace")
        defer { try? FileManager.default.removeItem(at: root) }

        let fileA = root.appendingPathComponent("first file.txt")
        let fileB = root.appendingPathComponent("second file.txt")
        try Data("alpha".utf8).write(to: fileA)
        try Data("beta".utf8).write(to: fileB)

        let archiveURL = root.appendingPathComponent("multi.zip")
        try await actor.create(at: archiveURL, format: .zip, from: [fileA, fileB])

        let entries = try await actor.list(archiveURL)
        XCTAssertEqual(entries.map(\.name).sorted(), ["first file.txt", "second file.txt"])

        let onlyFirst = entries.filter { $0.name == "first file.txt" }
        let dest = root.appendingPathComponent("selective", isDirectory: true)
        try await actor.extract(onlyFirst, from: archiveURL, to: dest)

        XCTAssertTrue(FileManager.default.fileExists(atPath: dest.appendingPathComponent("first file.txt").path))
        XCTAssertFalse(FileManager.default.fileExists(atPath: dest.appendingPathComponent("second file.txt").path))
    }

    func testCorruptZipThrowsCorruptArchive() async throws {
        let actor = ArchiveActor()
        let root = try makeTempDir("corrupt")
        defer { try? FileManager.default.removeItem(at: root) }

        let badZip = root.appendingPathComponent("broken.zip")
        try Data("not a zip".utf8).write(to: badZip)

        do {
            _ = try await actor.list(badZip)
            XCTFail("Expected corruptArchive error")
        } catch let error as ArchiveError {
            if case .corruptArchive = error { /* expected */ } else {
                XCTFail("Unexpected ArchiveError: \(error)")
            }
        }
    }

    func testDetectCompoundTarFormats() {
        XCTAssertEqual(ArchiveActor.detectFormat(for: URL(fileURLWithPath: "/tmp/a.tar.gz")), .tarGz)
        XCTAssertEqual(ArchiveActor.detectFormat(for: URL(fileURLWithPath: "/tmp/a.tgz")), .tarGz)
        XCTAssertEqual(ArchiveActor.detectFormat(for: URL(fileURLWithPath: "/tmp/a.tar.bz2")), .tarBz2)
        XCTAssertEqual(ArchiveActor.detectFormat(for: URL(fileURLWithPath: "/tmp/a.tar.xz")), .tarXz)
        XCTAssertEqual(ArchiveActor.detectFormat(for: URL(fileURLWithPath: "/tmp/a.7z")), .sevenZ)
        XCTAssertNil(ArchiveActor.detectFormat(for: URL(fileURLWithPath: "/tmp/a.gz")))
    }

    #if os(macOS)
    func testParseTarListingPreservesDirectoryNames() {
        let output = "folder/\nfolder/file.txt\n"
        let entries = ArchiveActor.parseTarListing(output)
        XCTAssertEqual(entries.count, 2)
        XCTAssertEqual(entries[0].name, "folder")
        XCTAssertTrue(entries[0].isDirectory)
        XCTAssertEqual(entries[1].name, "file.txt")
        XCTAssertFalse(entries[1].isDirectory)
    }

    func testParse7zSLTListingHandlesSpacesInPaths() {
        let output = """
        7-Zip [64] 17.05
        ----------
        Path = my folder
        Folder = +
        Size = 0
        Packed Size = 0
        Attributes = D

        Path = my folder/hello world.txt
        Size = 42
        Packed Size = 20
        Modified = 2026-01-02 03:04:05
        Attributes = A
        """
        let entries = ArchiveActor.parse7zSLTListing(output)
        XCTAssertEqual(entries.count, 2)
        XCTAssertEqual(entries[0].id, "my folder")
        XCTAssertTrue(entries[0].isDirectory)
        XCTAssertEqual(entries[1].id, "my folder/hello world.txt")
        XCTAssertEqual(entries[1].size, 42)
        XCTAssertEqual(entries[1].compressedSize, 20)
    }
    #endif
}
