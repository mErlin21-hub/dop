import Foundation
import XCTest
@testable import DOpusCore

final class FileInspectorServiceTests: XCTestCase {

    func testInspectFolderSizePermissionsAndChecksums() async throws {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("DOpusInspector-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }

        let fileURL = dir.appendingPathComponent("hello.txt")
        try Data("hello".utf8).write(to: fileURL)

        let hashes = try await FileInspectorService.computeHashes(for: fileURL)
        // Known SHA-256 and MD5 of ASCII "hello"
        XCTAssertEqual(hashes.sha256, "2cf24dba5fb0a30e26e83b2ac5b9e29e1b161e5c1fa7425e73043362938b9824")
        XCTAssertEqual(hashes.md5, "5d41402abc4b2a76b9719d911017c592")

        try FileInspectorService.setPermissions(0o751, on: fileURL)
        let inspectedFile = try await FileInspectorService.inspect(fileURL)
        XCTAssertEqual(inspectedFile.posixPermissions, 0o751)
        XCTAssertEqual(inspectedFile.octalPermissions, "0751")
        XCTAssertEqual(inspectedFile.symbolicPermissions, "rwxr-x--x")

        let inspectedDir = try await FileInspectorService.inspect(dir, calculateFolderSize: true)
        XCTAssertEqual(inspectedDir.size, 5)
        XCTAssertEqual(inspectedDir.itemCount, 1)
    }
}
