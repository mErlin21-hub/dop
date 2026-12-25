import Foundation
import XCTest
@testable import DOpusCore

final class BatchRenameEngineTests: XCTestCase {

    private func makeTempDir() throws -> URL {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("DOpusBatchRename-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    func testTokensCaseTransformPrefixSuffix() throws {
        let dir = try makeTempDir()
        defer { try? FileManager.default.removeItem(at: dir) }
        let a = dir.appendingPathComponent("photo.jpg")
        let b = dir.appendingPathComponent("sunset.png")
        try Data("a".utf8).write(to: a)
        try Data("b".utf8).write(to: b)

        var rule = BatchRenameRule(
            pattern: "[N]_[C]",
            prefix: "trip_",
            caseTransform: .uppercase,
            counterStart: 1,
            counterStep: 2,
            counterPadding: 3
        )
        let preview = BatchRenameEngine.preview(urls: [a, b], rule: rule)
        XCTAssertEqual(preview.map(\.proposedName), ["TRIP_PHOTO_001.jpg", "TRIP_SUNSET_003.png"])
        XCTAssertTrue(preview.allSatisfy { $0.conflict == nil && $0.changed })

        rule = BatchRenameRule(pattern: "[P]_[N].[E]")
        let parentPreview = BatchRenameEngine.preview(urls: [a], rule: rule)
        XCTAssertEqual(parentPreview.first?.proposedName, "\(dir.lastPathComponent)_photo.jpg")
    }

    func testRegexFindAndReplace() throws {
        let dir = try makeTempDir()
        defer { try? FileManager.default.removeItem(at: dir) }
        let f = dir.appendingPathComponent("IMG_2026_01.jpg")
        try Data("x".utf8).write(to: f)

        let rule = BatchRenameRule(
            findText: "IMG_(\\d+)_(\\d+)",
            replaceText: "vacation-$1-$2",
            useRegex: true
        )
        let preview = BatchRenameEngine.preview(urls: [f], rule: rule)
        XCTAssertEqual(preview.first?.proposedName, "vacation-2026-01.jpg")
    }

    func testDuplicateTargetConflictsAreDetected() throws {
        let dir = try makeTempDir()
        defer { try? FileManager.default.removeItem(at: dir) }
        let a = dir.appendingPathComponent("a.txt")
        let b = dir.appendingPathComponent("b.txt")
        try Data("a".utf8).write(to: a)
        try Data("b".utf8).write(to: b)

        let rule = BatchRenameRule(pattern: "same")
        let preview = BatchRenameEngine.preview(urls: [a, b], rule: rule)
        XCTAssertTrue(preview.allSatisfy { $0.conflict == "Duplicate target name" })
        XCTAssertThrowsError(try BatchRenameEngine.apply(preview))
    }

    func testCyclicSwapApplyAndUndo() throws {
        let dir = try makeTempDir()
        defer { try? FileManager.default.removeItem(at: dir) }
        let a = dir.appendingPathComponent("a.txt")
        let b = dir.appendingPathComponent("b.txt")
        try Data("CONTENT_A".utf8).write(to: a)
        try Data("CONTENT_B".utf8).write(to: b)

        let swapItems = [
            BatchRenamePreviewItem(sourceURL: a, originalName: "a.txt", proposedName: "b.txt", destinationURL: b, conflict: nil, changed: true),
            BatchRenamePreviewItem(sourceURL: b, originalName: "b.txt", proposedName: "a.txt", destinationURL: a, conflict: nil, changed: true)
        ]

        let record = try BatchRenameEngine.apply(swapItems)
        XCTAssertEqual(try String(contentsOf: a, encoding: .utf8), "CONTENT_B")
        XCTAssertEqual(try String(contentsOf: b, encoding: .utf8), "CONTENT_A")

        try BatchRenameEngine.undo(record)
        XCTAssertEqual(try String(contentsOf: a, encoding: .utf8), "CONTENT_A")
        XCTAssertEqual(try String(contentsOf: b, encoding: .utf8), "CONTENT_B")
    }
}
