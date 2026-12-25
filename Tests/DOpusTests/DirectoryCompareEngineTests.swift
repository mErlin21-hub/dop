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

    func testRecursiveCompareUsesRelativePaths() async throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("DOpusRecursiveCompare-\(UUID().uuidString)", isDirectory: true)
        let left = root.appendingPathComponent("L", isDirectory: true)
        let right = root.appendingPathComponent("R", isDirectory: true)
        let fm = FileManager.default
        defer { try? fm.removeItem(at: root) }

        try fm.createDirectory(at: left.appendingPathComponent("sub/nested"), withIntermediateDirectories: true)
        try fm.createDirectory(at: right.appendingPathComponent("sub/nested"), withIntermediateDirectories: true)
        try fm.createDirectory(at: left.appendingPathComponent("left_dir"), withIntermediateDirectories: true)
        try fm.createDirectory(at: right.appendingPathComponent("right_dir"), withIntermediateDirectories: true)

        let now = Date()
        let sameL = left.appendingPathComponent("sub/nested/same.txt")
        let sameR = right.appendingPathComponent("sub/nested/same.txt")
        try Data("same content".utf8).write(to: sameL)
        try Data("same content".utf8).write(to: sameR)
        try fm.setAttributes([.modificationDate: now], ofItemAtPath: sameL.path)
        try fm.setAttributes([.modificationDate: now], ofItemAtPath: sameR.path)

        try Data("left".utf8).write(to: left.appendingPathComponent("sub/only_left.txt"))
        try Data("right".utf8).write(to: right.appendingPathComponent("sub/only_right.txt"))
        try Data("nested left".utf8).write(to: left.appendingPathComponent("left_dir/item.txt"))
        try Data("nested right".utf8).write(to: right.appendingPathComponent("right_dir/item.txt"))

        let results = try await DirectoryCompareEngine.compare(
            leftDir: left,
            rightDir: right,
            recursive: true
        )
        let byPath = Dictionary(uniqueKeysWithValues: results.map { ($0.name, $0) })

        XCTAssertEqual(byPath["sub/nested/same.txt"]?.status, .identical)
        XCTAssertEqual(byPath["sub/nested/same.txt"]?.id, "sub/nested/same.txt")
        XCTAssertEqual(byPath["sub/only_left.txt"]?.status, .leftOnly)
        XCTAssertEqual(byPath["sub/only_right.txt"]?.status, .rightOnly)
        XCTAssertEqual(byPath["left_dir"]?.status, .leftOnly)
        XCTAssertEqual(byPath["left_dir/item.txt"]?.status, .leftOnly)
        XCTAssertEqual(byPath["right_dir"]?.status, .rightOnly)
        XCTAssertEqual(byPath["right_dir/item.txt"]?.status, .rightOnly)
    }

    func testExcludeGlobPatterns() async throws {
        XCTAssertTrue(DirectoryCompareEngine.matchesExcludePattern(".git", patterns: [".git", ".DS_Store"]))
        XCTAssertTrue(DirectoryCompareEngine.matchesExcludePattern(".git/HEAD", patterns: [".git"]))
        XCTAssertTrue(DirectoryCompareEngine.matchesExcludePattern("a/b/node_modules/pkg/index.js", patterns: ["node_modules"]))
        XCTAssertTrue(DirectoryCompareEngine.matchesExcludePattern("logs/app.log", patterns: ["*.log"]))
        XCTAssertFalse(DirectoryCompareEngine.matchesExcludePattern("src/main.swift", patterns: [".git", "*.log", "node_modules"]))

        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("DOpusExcludeCompare-\(UUID().uuidString)", isDirectory: true)
        let left = root.appendingPathComponent("L", isDirectory: true)
        let right = root.appendingPathComponent("R", isDirectory: true)
        let fm = FileManager.default
        defer { try? fm.removeItem(at: root) }

        try fm.createDirectory(at: left.appendingPathComponent(".git"), withIntermediateDirectories: true)
        try fm.createDirectory(at: left.appendingPathComponent("node_modules/pkg"), withIntermediateDirectories: true)
        try fm.createDirectory(at: left.appendingPathComponent("src"), withIntermediateDirectories: true)
        try fm.createDirectory(at: right.appendingPathComponent("src"), withIntermediateDirectories: true)

        try Data("ref".utf8).write(to: left.appendingPathComponent(".git/HEAD"))
        try Data("mod".utf8).write(to: left.appendingPathComponent("node_modules/pkg/index.js"))
        try Data("log".utf8).write(to: left.appendingPathComponent("src/debug.log"))
        try Data("code".utf8).write(to: left.appendingPathComponent("src/keep.swift"))
        try Data("code".utf8).write(to: right.appendingPathComponent("src/keep.swift"))

        let results = try await DirectoryCompareEngine.compare(
            leftDir: left,
            rightDir: right,
            includeHidden: true,
            recursive: true,
            excludePatterns: [".git", "*.log", "node_modules"]
        )
        let names = Set(results.map(\.name))

        XCTAssertTrue(names.contains("src/keep.swift"))
        XCTAssertFalse(names.contains(".git"))
        XCTAssertFalse(names.contains(".git/HEAD"))
        XCTAssertFalse(names.contains("node_modules"))
        XCTAssertFalse(names.contains("node_modules/pkg/index.js"))
        XCTAssertFalse(names.contains("src/debug.log"))
    }

    func testRecursiveSHA256MatchAndMismatch() async throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("DOpusRecursiveSHA-\(UUID().uuidString)", isDirectory: true)
        let left = root.appendingPathComponent("L", isDirectory: true)
        let right = root.appendingPathComponent("R", isDirectory: true)
        let fm = FileManager.default
        defer { try? fm.removeItem(at: root) }

        try fm.createDirectory(at: left.appendingPathComponent("deep/a"), withIntermediateDirectories: true)
        try fm.createDirectory(at: right.appendingPathComponent("deep/a"), withIntermediateDirectories: true)

        let now = Date()
        let matchL = left.appendingPathComponent("deep/a/match.txt")
        let matchR = right.appendingPathComponent("deep/a/match.txt")
        try Data("123456".utf8).write(to: matchL)
        try Data("123456".utf8).write(to: matchR)
        try fm.setAttributes([.modificationDate: now], ofItemAtPath: matchL.path)
        try fm.setAttributes([.modificationDate: now], ofItemAtPath: matchR.path)

        let mismatchL = left.appendingPathComponent("deep/a/mismatch.txt")
        let mismatchR = right.appendingPathComponent("deep/a/mismatch.txt")
        try Data("abcdef".utf8).write(to: mismatchL)
        try Data("123456".utf8).write(to: mismatchR)
        try fm.setAttributes([.modificationDate: now], ofItemAtPath: mismatchL.path)
        try fm.setAttributes([.modificationDate: now], ofItemAtPath: mismatchR.path)

        let results = try await DirectoryCompareEngine.compare(
            leftDir: left,
            rightDir: right,
            verifyChecksum: true,
            recursive: true
        )
        let byPath = Dictionary(uniqueKeysWithValues: results.map { ($0.name, $0.status) })

        XCTAssertEqual(byPath["deep/a/match.txt"], .identical)
        XCTAssertEqual(byPath["deep/a/mismatch.txt"], .different)
    }

    func testOrphanURLsForMirrorMode() async throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("DOpusOrphans-\(UUID().uuidString)", isDirectory: true)
        let left = root.appendingPathComponent("L", isDirectory: true)
        let right = root.appendingPathComponent("R", isDirectory: true)
        let fm = FileManager.default
        defer { try? fm.removeItem(at: root) }

        try fm.createDirectory(at: left, withIntermediateDirectories: true)
        try fm.createDirectory(at: right, withIntermediateDirectories: true)

        let leftOnlyURL = left.appendingPathComponent("only_left.txt")
        let rightOnlyURL = right.appendingPathComponent("only_right.txt")
        let sharedL = left.appendingPathComponent("shared.txt")
        let sharedR = right.appendingPathComponent("shared.txt")
        try Data("l".utf8).write(to: leftOnlyURL)
        try Data("r".utf8).write(to: rightOnlyURL)
        try Data("s".utf8).write(to: sharedL)
        try Data("s".utf8).write(to: sharedR)

        let entries = try await DirectoryCompareEngine.compare(leftDir: left, rightDir: right)

        let l2rOrphans = DirectoryCompareEngine.orphanURLs(in: entries, mirrorLeftToRight: true)
        XCTAssertEqual(l2rOrphans.map(\.lastPathComponent), ["only_right.txt"])

        let r2lOrphans = DirectoryCompareEngine.orphanURLs(in: entries, mirrorLeftToRight: false)
        XCTAssertEqual(r2lOrphans.map(\.lastPathComponent), ["only_left.txt"])
    }
}
