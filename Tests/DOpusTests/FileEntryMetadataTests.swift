import XCTest
@testable import DOpusCore
import Foundation

final class FileEntryMetadataTests: XCTestCase {

    func testPermissionsTextFormatting() {
        let dir = FileEntry(
            url: URL(fileURLWithPath: "/tmp/bin"),
            isDirectory: true,
            size: 0,
            modificationDate: nil,
            posixPermissions: 0o755
        )
        XCTAssertEqual(dir.permissionsText, "rwxr-xr-x")

        let file = FileEntry(
            url: URL(fileURLWithPath: "/tmp/notes.txt"),
            isDirectory: false,
            size: 12,
            modificationDate: nil,
            posixPermissions: 0o644
        )
        XCTAssertEqual(file.permissionsText, "rw-r--r--")

        let unknown = FileEntry(
            url: URL(fileURLWithPath: "/tmp/unknown"),
            isDirectory: false,
            size: 0,
            modificationDate: nil
        )
        XCTAssertEqual(unknown.permissionsText, "--")

        let parent = FileEntry.parentEntry(for: URL(fileURLWithPath: "/tmp"))
        XCTAssertEqual(parent.permissionsText, "--")
    }

    func testExtensionTextFormatting() {
        let file = FileEntry(
            url: URL(fileURLWithPath: "/tmp/Report.PDF"),
            isDirectory: false,
            size: 128,
            modificationDate: nil
        )
        XCTAssertEqual(file.extensionText, "pdf")

        let dir = FileEntry(
            url: URL(fileURLWithPath: "/tmp/Folder.v2"),
            isDirectory: true,
            size: 0,
            modificationDate: nil
        )
        XCTAssertEqual(dir.extensionText, "")

        let parent = FileEntry.parentEntry(for: URL(fileURLWithPath: "/tmp"))
        XCTAssertEqual(parent.extensionText, "")
    }

    func testListDirectoryPopulatesCreationDateAndPermissions() async throws {
        let base = FileManager.default.temporaryDirectory
            .appendingPathComponent("DOpusMetaTests-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: base, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: base) }

        let fileURL = base.appendingPathComponent("sample.txt")
        try Data("hello".utf8).write(to: fileURL)

        let entries = try await FileSystemActor().listDirectory(base)
        guard let sample = entries.first(where: { $0.name == "sample.txt" }) else {
            XCTFail("Expected sample.txt in listing")
            return
        }

        XCTAssertNotNil(sample.creationDate)
        XCTAssertNotNil(sample.posixPermissions)
        XCTAssertEqual(sample.permissionsText.count, 9)
        XCTAssertEqual(sample.extensionText, "txt")
    }
}
