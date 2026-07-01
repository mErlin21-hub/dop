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
}
