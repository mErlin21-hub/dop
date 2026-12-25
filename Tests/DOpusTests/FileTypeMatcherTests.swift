import XCTest
@testable import DOpusCore
import Foundation
import UniformTypeIdentifiers

final class FileTypeMatcherTests: XCTestCase {

    private func makeEntry(
        name: String,
        size: Int64 = 100,
        contentType: UTType = .data
    ) -> FileEntry {
        FileEntry(
            url: URL(fileURLWithPath: "/tmp/\(name)"),
            isDirectory: false,
            size: size,
            modificationDate: Date(),
            contentType: contentType
        )
    }

    func testExtensionMatchingIsCaseInsensitive() {
        let rule = FileTypeRule(
            name: "PDF",
            conditions: [.hasExtension("pdf")],
            action: .quickLook
        )
        let matcher = FileTypeMatcher(rules: [rule])

        XCTAssertNotNil(matcher.findMatchingRule(for: makeEntry(name: "Report.PDF")))
        XCTAssertNotNil(matcher.findMatchingRule(for: makeEntry(name: "notes.pdf")))
        XCTAssertNil(matcher.findMatchingRule(for: makeEntry(name: "notes.txt")))
    }

    func testFilenameGlobWildcards() {
        let starRule = FileTypeRule(
            name: "Logs",
            conditions: [.filenameGlob("app-*.log")],
            action: .quickLook
        )
        let qRule = FileTypeRule(
            name: "Single char",
            conditions: [.filenameGlob("item?.txt")],
            action: .runCommand(template: "cat {p}")
        )
        let matcher = FileTypeMatcher(rules: [starRule, qRule])

        XCTAssertEqual(matcher.findMatchingRule(for: makeEntry(name: "app-2026.log"))?.name, "Logs")
        XCTAssertNil(matcher.findMatchingRule(for: makeEntry(name: "other.log")))
        XCTAssertEqual(matcher.findMatchingRule(for: makeEntry(name: "item1.txt"))?.name, "Single char")
        XCTAssertNil(matcher.findMatchingRule(for: makeEntry(name: "item12.txt")))
    }

    func testMultipleConditionsAreANDed() {
        let rule = FileTypeRule(
            name: "Large Text",
            conditions: [.hasExtension("txt"), .sizeRange(1024...10_000)],
            action: .quickLook
        )
        let matcher = FileTypeMatcher(rules: [rule])

        XCTAssertNil(matcher.findMatchingRule(for: makeEntry(name: "small.txt", size: 128)))
        XCTAssertNil(matcher.findMatchingRule(for: makeEntry(name: "large.bin", size: 2048)))
        XCTAssertNotNil(matcher.findMatchingRule(for: makeEntry(name: "large.txt", size: 2048)))
    }

    func testPriorityAndDisabledRules() {
        let low = FileTypeRule(
            name: "Low",
            conditions: [.hasExtension("md")],
            action: .quickLook,
            priority: 1,
            isEnabled: true
        )
        let highDisabled = FileTypeRule(
            name: "High Disabled",
            conditions: [.hasExtension("md")],
            action: .archive,
            priority: 100,
            isEnabled: false
        )
        let mid = FileTypeRule(
            name: "Mid",
            conditions: [.hasExtension("md")],
            action: .openWith(bundleID: "com.apple.TextEdit"),
            priority: 10,
            isEnabled: true
        )
        let matcher = FileTypeMatcher(rules: [low, highDisabled, mid])

        XCTAssertEqual(matcher.findMatchingRule(for: makeEntry(name: "README.md"))?.name, "Mid")
    }

    func testIsArchiveDetectsCommonFormats() {
        let matcher = FileTypeMatcher()
        for name in ["a.zip", "b.tar", "c.tar.gz", "c2.tgz", "d.tar.bz2", "e.tar.xz", "f.7z"] {
            XCTAssertTrue(matcher.isArchive(makeEntry(name: name)), "Expected archive for \(name)")
        }
        for name in ["notes.txt", "raw.bz2", "raw.xz"] {
            XCTAssertFalse(matcher.isArchive(makeEntry(name: name)), "Did not expect archive for \(name)")
        }
    }

    @MainActor
    func testStoreKeepsRulesSortedByPriorityAndMoves() {
        let suiteName = "FileTypeMatcherTests.\(UUID().uuidString)"
        let suite = UserDefaults(suiteName: suiteName)!
        defer { suite.removePersistentDomain(forName: suiteName) }

        let store = CoreFileTypeRulesStore(userDefaults: suite)
        store.addRule(name: "First", condition: .hasExtension("txt"), action: .quickLook)
        store.addRule(name: "Second", condition: .filenameGlob("*.log"), action: .archive)

        XCTAssertEqual(store.rules.map(\.name), ["Second", "First"])

        // Move "Second" (index 0) down past "First" using SwiftUI move semantics (toOffset: 2).
        store.move(fromOffsets: IndexSet(integer: 0), toOffset: 2)
        XCTAssertEqual(store.rules.map(\.name), ["First", "Second"])
        XCTAssertGreaterThan(store.rules[0].priority, store.rules[1].priority)
    }

    func testSyncedSettingsDecodesLegacyPayloadAndRoundTripsNewKeys() throws {
        let legacyJSON = """
        {
            "showFavorites": false,
            "foldersFirst": true,
            "showOperationLog": true,
            "showSystemStatusFooter": true,
            "showSelectedSummary": true,
            "defaultConflictPolicy": "overwrite",
            "confirmMoveToTrash": false,
            "enableDebugOnLaunch": false,
            "buttonBarRows": 2,
            "favorites": [],
            "buttonBarSlots": []
        }
        """.data(using: .utf8)!

        let decodedLegacy = try JSONDecoder().decode(SyncedSettings.self, from: legacyJSON)
        XCTAssertFalse(decodedLegacy.showFavorites)
        XCTAssertEqual(decodedLegacy.buttonBarRows, 2)
        XCTAssertTrue(decodedLegacy.shellVariables.isEmpty)
        XCTAssertTrue(decodedLegacy.fileTypeRules.isEmpty)

        let suiteName = "SyncedSettingsTests.\(UUID().uuidString)"
        let suite = UserDefaults(suiteName: suiteName)!
        defer { suite.removePersistentDomain(forName: suiteName) }

        let rule = FileTypeRule(
            name: "Markdown",
            conditions: [.hasExtension("md")],
            action: .quickLook,
            priority: 5,
            isEnabled: true
        )
        let original = SyncedSettings(
            shellVariables: ["EDITOR": "vim"],
            fileTypeRules: [rule]
        )
        original.applyToDefaults(suite)

        let loaded = SyncedSettings.fromDefaults(suite)
        XCTAssertEqual(loaded.shellVariables["EDITOR"], "vim")
        XCTAssertEqual(loaded.fileTypeRules.count, 1)
        XCTAssertEqual(loaded.fileTypeRules.first?.name, "Markdown")
    }

    func testEmptyConditionsNeverMatch() {
        let rule = FileTypeRule(name: "Empty", conditions: [], action: .quickLook)
        let matcher = FileTypeMatcher(rules: [rule])
        XCTAssertNil(matcher.findMatchingRule(for: makeEntry(name: "anything.txt")))
    }

    func testUnknownUTTypeDoesNotMatchFallbackData() {
        let rule = FileTypeRule(
            name: "Bogus UTI",
            conditions: [.contentType("com.example.definitely-not-a-real-uti")],
            action: .quickLook
        )
        let matcher = FileTypeMatcher(rules: [rule])
        XCTAssertNil(matcher.findMatchingRule(for: makeEntry(name: "file.bin", contentType: .data)))
    }

    func testLeadingDotExtensionMatches() {
        let rule = FileTypeRule(
            name: "PDF",
            conditions: [.hasExtension(".pdf")],
            action: .quickLook
        )
        let matcher = FileTypeMatcher(rules: [rule])
        XCTAssertNotNil(matcher.findMatchingRule(for: makeEntry(name: "doc.pdf")))
    }

    func testIterativeGlobHandlesPathologicalPatternQuickly() {
        let rule = FileTypeRule(
            name: "Glob",
            conditions: [.filenameGlob("*a*a*a*a*a*a*b")],
            action: .quickLook
        )
        let matcher = FileTypeMatcher(rules: [rule])
        let input = String(repeating: "a", count: 40) + "c"
        XCTAssertNil(matcher.findMatchingRule(for: makeEntry(name: input)))
    }

    func testInvertedSizeRangeDecodingThrows() {
        let json = """
        { "sizeRange": { "lower": 500, "upper": 100 } }
        """.data(using: .utf8)!
        XCTAssertThrowsError(try JSONDecoder().decode(MatchCondition.self, from: json))
    }
}
