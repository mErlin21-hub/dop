import Foundation
import XCTest
@testable import DOpusCore

final class TextDiffEngineTests: XCTestCase {

    func testIdenticalStrings() {
        let text = "line 1\nline 2\nline 3"
        let result = TextDiffEngine.diff(left: text, right: text)

        XCTAssertEqual(result.summary, DiffSummary(added: 0, removed: 0, changed: 0))
        XCTAssertEqual(result.summary.totalChanges, 0)
        XCTAssertEqual(result.rows.count, 3)
        XCTAssertTrue(result.rows.allSatisfy { $0.kind == .unchanged })
        XCTAssertEqual(result.rows.map(\.leftLineNumber), [1, 2, 3])
        XCTAssertEqual(result.rows.map(\.rightLineNumber), [1, 2, 3])
    }

    func testInsertions() {
        let left = "a\nc"
        let right = "a\nb\nc"
        let result = TextDiffEngine.diff(left: left, right: right)

        XCTAssertEqual(result.summary, DiffSummary(added: 1, removed: 0, changed: 0))
        XCTAssertEqual(result.rows.map(\.kind), [.unchanged, .added, .unchanged])
        XCTAssertNil(result.rows[1].leftLineNumber)
        XCTAssertEqual(result.rows[1].rightLineNumber, 2)
        XCTAssertEqual(result.rows[1].rightText, "b")
    }

    func testDeletions() {
        let left = "a\nb\nc"
        let right = "a\nc"
        let result = TextDiffEngine.diff(left: left, right: right)

        XCTAssertEqual(result.summary, DiffSummary(added: 0, removed: 1, changed: 0))
        XCTAssertEqual(result.rows.map(\.kind), [.unchanged, .removed, .unchanged])
        XCTAssertEqual(result.rows[1].leftLineNumber, 2)
        XCTAssertNil(result.rows[1].rightLineNumber)
        XCTAssertEqual(result.rows[1].leftText, "b")
    }

    func testModifiedLinesPairAsChanged() {
        let left = "header\nold 1\nold 2\nfooter"
        let right = "header\nnew 1\nnew 2\nnew 3\nfooter"
        let result = TextDiffEngine.diff(left: left, right: right)

        XCTAssertEqual(result.summary, DiffSummary(added: 1, removed: 0, changed: 2))
        XCTAssertEqual(result.rows.map(\.kind), [.unchanged, .changed, .changed, .added, .unchanged])
        XCTAssertEqual(result.rows[1].leftText, "old 1")
        XCTAssertEqual(result.rows[1].rightText, "new 1")
        XCTAssertEqual(result.rows[2].leftText, "old 2")
        XCTAssertEqual(result.rows[2].rightText, "new 2")
        XCTAssertEqual(result.rows[3].rightText, "new 3")
    }

    func testIgnoreWhitespace() {
        let left = "let   x = 1\n  return x"
        let right = "let x = 1\n\treturn   x  "

        let strict = TextDiffEngine.diff(left: left, right: right, ignoreWhitespace: false)
        XCTAssertGreaterThan(strict.summary.totalChanges, 0)

        let relaxed = TextDiffEngine.diff(left: left, right: right, ignoreWhitespace: true)
        XCTAssertEqual(relaxed.summary.totalChanges, 0)
        XCTAssertTrue(relaxed.rows.allSatisfy { $0.kind == .unchanged })
    }

    func testIgnoreCase() {
        let left = "Hello World\nSwift"
        let right = "hello world\nswift"

        let strict = TextDiffEngine.diff(left: left, right: right, ignoreCase: false)
        XCTAssertEqual(strict.summary.changed, 2)

        let relaxed = TextDiffEngine.diff(left: left, right: right, ignoreCase: true)
        XCTAssertEqual(relaxed.summary.totalChanges, 0)
        XCTAssertTrue(relaxed.rows.allSatisfy { $0.kind == .unchanged })
    }

    func testCRLFvsLFNormalization() {
        let left = "alpha\r\nbeta\r\ngamma\r\n"
        let right = "alpha\nbeta\ngamma\n"
        let result = TextDiffEngine.diff(left: left, right: right)

        XCTAssertEqual(result.summary.totalChanges, 0)
        XCTAssertEqual(result.rows.count, 3)
        XCTAssertEqual(result.rows.map(\.leftText), ["alpha", "beta", "gamma"])
    }

    func testEmptyFiles() {
        let bothEmpty = TextDiffEngine.diff(left: "", right: "")
        XCTAssertTrue(bothEmpty.rows.isEmpty)
        XCTAssertEqual(bothEmpty.summary.totalChanges, 0)

        let leftEmpty = TextDiffEngine.diff(left: "", right: "one\ntwo")
        XCTAssertEqual(leftEmpty.summary, DiffSummary(added: 2, removed: 0, changed: 0))
        XCTAssertEqual(leftEmpty.rows.count, 2)

        let rightEmpty = TextDiffEngine.diff(left: "one\ntwo", right: "")
        XCTAssertEqual(rightEmpty.summary, DiffSummary(added: 0, removed: 2, changed: 0))
        XCTAssertEqual(rightEmpty.rows.count, 2)
    }

    func testBinaryFileNULRejection() async throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("DOpusDiff-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }

        let textURL = root.appendingPathComponent("a.txt")
        let binURL = root.appendingPathComponent("b.bin")
        try Data("hello\nworld\n".utf8).write(to: textURL)
        try Data([0x48, 0x65, 0x00, 0x6c, 0x6f]).write(to: binURL)

        do {
            _ = try await TextDiffEngine.diffFiles(leftURL: textURL, rightURL: binURL)
            XCTFail("Expected binaryFile error for file containing NUL byte")
        } catch let error as TextDiffError {
            if case .binaryFile(let url) = error {
                XCTAssertEqual(url.lastPathComponent, "b.bin")
            } else {
                XCTFail("Unexpected TextDiffError: \(error)")
            }
        }
    }
}
