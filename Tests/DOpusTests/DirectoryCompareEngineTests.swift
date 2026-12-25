import Foundation
import XCTest
@testable import DOpusCore

final class DirectoryCompareEngineTests: XCTestCase {

    func testCompareDetectsOnlyNewerDifferentAndIdentical() async throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("DOpusCompare-\(UUID().uuidString)", isDirectory: true)
        let left = root.appendingPathComponent("L", isDirectory: true)
        let right = root.appendingPathComponent("R", isDirectory: true)
        try FileManager.default.createDirectory(at: left, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: right, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }

        let now = Date()
        let older = now.addingTimeInterval(-60)

        try Data("l".utf8).write(to: left.appendingPathComponent("left_only.txt"))
        try Data("r".utf8).write(to: right.appendingPathComponent("right_only.txt"))

        let sameL = left.appendingPathComponent("same.txt")
        let sameR = right.appendingPathComponent("same.txt")
        try Data("hello".utf8).write(to: sameL)
        try Data("hello".utf8).write(to: sameR)
        try FileManager.default.setAttributes([.modificationDate: now], ofItemAtPath: sameL.path)
        try FileManager.default.setAttributes([.modificationDate: now], ofItemAtPath: sameR.path)

        let diffL = left.appendingPathComponent("diff.txt")
        let diffR = right.appendingPathComponent("diff.txt")
        try Data("abcd".utf8).write(to: diffL)
        try Data("wxyz".utf8).write(to: diffR)
        try FileManager.default.setAttributes([.modificationDate: now], ofItemAtPath: diffL.path)
        try FileManager.default.setAttributes([.modificationDate: now], ofItemAtPath: diffR.path)

        let newerL = left.appendingPathComponent("newer.txt")
        let newerR = right.appendingPathComponent("newer.txt")
        try Data("new".utf8).write(to: newerL)
        try Data("old".utf8).write(to: newerR)
        try FileManager.default.setAttributes([.modificationDate: now], ofItemAtPath: newerL.path)
        try FileManager.default.setAttributes([.modificationDate: older], ofItemAtPath: newerR.path)

        let results = try await DirectoryCompareEngine.compare(leftDir: left, rightDir: right, verifyChecksum: true)
        let byName = Dictionary(uniqueKeysWithValues: results.map { ($0.name, $0.status) })

        XCTAssertEqual(byName["left_only.txt"], .leftOnly)
        XCTAssertEqual(byName["right_only.txt"], .rightOnly)
        XCTAssertEqual(byName["same.txt"], .identical)
        XCTAssertEqual(byName["diff.txt"], .different)
        XCTAssertEqual(byName["newer.txt"], .leftNewer)
    }
}
