import XCTest
@testable import DOpusCore

final class GitStatusActorTests: XCTestCase {

    // MARK: - status(forCode:) mapping

    func testUntracked() {
        XCTAssertEqual(GitStatusActor.status(forCode: "??"), .untracked)
    }

    func testIgnored() {
        XCTAssertEqual(GitStatusActor.status(forCode: "!!"), .ignored)
    }

    func testConflicted() {
        XCTAssertEqual(GitStatusActor.status(forCode: "UU"), .conflicted)
        XCTAssertEqual(GitStatusActor.status(forCode: "AU"), .conflicted)
        XCTAssertEqual(GitStatusActor.status(forCode: "UD"), .conflicted)
        XCTAssertEqual(GitStatusActor.status(forCode: "AA"), .conflicted)
        XCTAssertEqual(GitStatusActor.status(forCode: "DD"), .conflicted)
    }

    func testStaged() {
        XCTAssertEqual(GitStatusActor.status(forCode: "A "), .staged)
        XCTAssertEqual(GitStatusActor.status(forCode: "M "), .staged)
    }

    func testModified() {
        XCTAssertEqual(GitStatusActor.status(forCode: " M"), .modified)
    }

    func testRenamed() {
        XCTAssertEqual(GitStatusActor.status(forCode: "R "), .renamed)
    }

    func testDeleted() {
        XCTAssertEqual(GitStatusActor.status(forCode: " D"), .deleted)
    }

    func testTypeChanged() {
        XCTAssertEqual(GitStatusActor.status(forCode: " T"), .typeChanged)
    }

    func testUnmodified() {
        XCTAssertEqual(GitStatusActor.status(forCode: "  "), .unmodified)
    }

    func testMalformedCodeDefaultsToUnmodified() {
        XCTAssertEqual(GitStatusActor.status(forCode: ""), .unmodified)
        XCTAssertEqual(GitStatusActor.status(forCode: "X"), .unmodified)
    }

    // MARK: - Precedence

    func testConflictBeatsStaged() {
        // 'U' in either column must win over a staged-looking code.
        XCTAssertEqual(GitStatusActor.status(forCode: "MU"), .conflicted)
    }

    func testStagedBeatsModifiedWhenBothColumnsSet() {
        // Staging column non-space is reported as staged before working-tree modified.
        XCTAssertEqual(GitStatusActor.status(forCode: "MM"), .staged)
    }

    // MARK: - Non-repository directory

    func testNonRepositoryReturnsEmptyStatuses() async throws {
        let actor = GitStatusActor()
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("dopus-git-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let statuses = await actor.getStatuses(in: tempDir)
        XCTAssertTrue(statuses.isEmpty)
        let isRepo = await actor.isRepository(tempDir)
        XCTAssertFalse(isRepo)
    }

    func testParsePorcelainZHandlesSpacesUnicodeAndRenames() {
        let root = URL(fileURLWithPath: "/tmp/repo")
        var raw = Data()
        raw.append(contentsOf: "?? file with spaces.txt".utf8)
        raw.append(0)
        raw.append(contentsOf: "?? café.md".utf8)
        raw.append(0)
        raw.append(contentsOf: "R  new name.txt".utf8)
        raw.append(0)
        raw.append(contentsOf: "old name.txt".utf8)
        raw.append(0)

        let statuses = GitStatusActor.parsePorcelainZ(raw, repoRoot: root)
        let canonRoot = root.resolvingSymlinksInPath().standardizedFileURL
        XCTAssertEqual(statuses[canonRoot.appendingPathComponent("file with spaces.txt")], .untracked)
        XCTAssertEqual(statuses[canonRoot.appendingPathComponent("café.md")], .untracked)
        XCTAssertEqual(statuses[canonRoot.appendingPathComponent("new name.txt")], .renamed)
        XCTAssertNil(statuses[canonRoot.appendingPathComponent("old name.txt")])
    }
}
