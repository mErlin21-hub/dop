import XCTest
@testable import DOpusCore
import Foundation

final class SearchActorTests: XCTestCase {

    private func makeTempDir(_ prefix: String) throws -> URL {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("dopus-search-\(prefix)-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    private func write(_ text: String, to url: URL) {
        FileManager.default.createFile(atPath: url.path, contents: Data(text.utf8))
    }

    // MARK: - Content search

    func testSearchContentFindsMatchingLine() async throws {
        let actor = SearchActor()
        let root = try makeTempDir("content")
        defer { try? FileManager.default.removeItem(at: root) }

        write("line one\nneedle here\nline three\n", to: root.appendingPathComponent("a.txt"))
        write("nothing to see\n", to: root.appendingPathComponent("b.txt"))

        var matches: [SearchMatch] = []
        for try await match in actor.searchContent(pattern: "needle", in: root) {
            matches.append(match)
        }

        XCTAssertEqual(matches.count, 1)
        XCTAssertEqual(matches.first?.file.name, "a.txt")
        XCTAssertEqual(matches.first?.lineNumber, 2)
        XCTAssertTrue(matches.first?.lineText.contains("needle") ?? false)
    }

    func testSearchContentIsCaseInsensitiveByDefault() async throws {
        let actor = SearchActor()
        let root = try makeTempDir("caseinsensitive")
        defer { try? FileManager.default.removeItem(at: root) }

        write("Hello World\n", to: root.appendingPathComponent("greet.txt"))

        var count = 0
        for try await _ in actor.searchContent(pattern: "hello", in: root) {
            count += 1
        }
        XCTAssertEqual(count, 1)
    }

    func testSearchContentCaseSensitiveExcludesMismatch() async throws {
        let actor = SearchActor()
        let root = try makeTempDir("casesensitive")
        defer { try? FileManager.default.removeItem(at: root) }

        write("Hello World\n", to: root.appendingPathComponent("greet.txt"))

        var count = 0
        let options = SearchOptions(caseSensitive: true)
        for try await _ in actor.searchContent(pattern: "hello", in: root, options: options) {
            count += 1
        }
        XCTAssertEqual(count, 0)
    }

    func testSearchContentNoMatchesYieldsEmpty() async throws {
        let actor = SearchActor()
        let root = try makeTempDir("nomatch")
        defer { try? FileManager.default.removeItem(at: root) }

        write("alpha\nbeta\n", to: root.appendingPathComponent("a.txt"))

        var count = 0
        for try await _ in actor.searchContent(pattern: "gamma", in: root) {
            count += 1
        }
        XCTAssertEqual(count, 0)
    }

    func testSearchContentInvalidRegexThrows() async throws {
        let actor = SearchActor()
        let root = try makeTempDir("badregex")
        defer { try? FileManager.default.removeItem(at: root) }

        write("text\n", to: root.appendingPathComponent("a.txt"))

        do {
            for try await _ in actor.searchContent(pattern: "[invalid(", in: root) { }
            XCTFail("Expected invalid regex to throw")
        } catch {
            // expected — NSRegularExpression rejects the malformed pattern
        }
    }

    func testSearchContentMatchesLastLineWithoutCrashing() async throws {
        let actor = SearchActor()
        let root = try makeTempDir("lastline")
        defer { try? FileManager.default.removeItem(at: root) }

        write("single-line needle", to: root.appendingPathComponent("one.txt"))
        write("first\nsecond\nfinal needle", to: root.appendingPathComponent("multi.txt"))

        var matches: [SearchMatch] = []
        for try await match in actor.searchContent(pattern: "needle", in: root) {
            matches.append(match)
        }

        XCTAssertEqual(matches.count, 2)
    }

    func testSearchContentWithZeroContextLinesDoesNotCrash() async throws {
        let actor = SearchActor()
        let root = try makeTempDir("nocontext")
        defer { try? FileManager.default.removeItem(at: root) }

        write("alpha\nneedle\nbeta", to: root.appendingPathComponent("a.txt"))

        var matches: [SearchMatch] = []
        let options = SearchOptions(contextLines: 0)
        for try await match in actor.searchContent(pattern: "needle", in: root, options: options) {
            matches.append(match)
        }

        XCTAssertEqual(matches.count, 1)
        XCTAssertTrue(matches.first?.context.isEmpty ?? false)
    }

    func testSearchContentWholeWordsExcludesSubstrings() async throws {
        let actor = SearchActor()
        let root = try makeTempDir("wholewords")
        defer { try? FileManager.default.removeItem(at: root) }

        write("cat\ncatalog\nthe cat sat\n", to: root.appendingPathComponent("words.txt"))

        var matches: [SearchMatch] = []
        let options = SearchOptions(wholeWords: true)
        for try await match in actor.searchContent(pattern: "cat", in: root, options: options) {
            matches.append(match)
        }

        XCTAssertEqual(matches.count, 2)
    }

    func testSpotlightPredicateHandlesSpecialCharacters() {
        let inputs = [
            "simple",
            "it's a \"test\"",
            "100% %@ %d",
            "file\\with\\slashes"
        ]
        for query in inputs {
            let predicate = SearchActor.makeSpotlightPredicate(query: query)
            XCTAssertTrue(predicate.predicateFormat.contains("LIKE[cd]"))
        }
    }

    func testSearchContentSkipsBinaryFilesWithNulBytes() async throws {
        let actor = SearchActor()
        let root = try makeTempDir("binary")
        defer { try? FileManager.default.removeItem(at: root) }

        let binURL = root.appendingPathComponent("blob.bin")
        var binData = Data("prefix needle ".utf8)
        binData.append(0x00)
        binData.append(Data("suffix".utf8))
        try binData.write(to: binURL)

        let textURL = root.appendingPathComponent("note.txt")
        write("clean needle line\n", to: textURL)

        var matches: [SearchMatch] = []
        for try await match in actor.searchContent(pattern: "needle", in: root) {
            matches.append(match)
        }

        XCTAssertEqual(matches.map(\.file.name), ["note.txt"])
    }

    func testSearchSpotlightCompletesOffMainRunLoop() async throws {
        let actor = SearchActor()
        let root = try makeTempDir("spotlight-queue")
        defer { try? FileManager.default.removeItem(at: root) }
        write("sample", to: root.appendingPathComponent("dopus-probe.txt"))

        let finished = try await Task.detached {
            var count = 0
            for try await _ in actor.searchSpotlight(query: "dopus-probe-unlikely-xyz", in: root) {
                count += 1
            }
            return count >= 0
        }.value
        XCTAssertTrue(finished)
    }
}
