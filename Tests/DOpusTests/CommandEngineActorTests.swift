import XCTest
@testable import DOpusCore

final class CommandEngineActorTests: XCTestCase {
    func testShellCommandCapturesOutput() async throws {
        let actor = CommandEngineActor()
        let context = CommandContext(
            sourceDirectory: URL(fileURLWithPath: "/tmp")
        )

        let operation = try await actor.execute(
            .shell(template: "printf 'visible output'", label: "Output Test", openInTerminal: false),
            context: context
        )

        guard case .completed = operation.state else {
            return XCTFail("Expected the shell operation to complete")
        }
        XCTAssertEqual(operation.output, ["visible output"])
        XCTAssertNotNil(operation.startedAt)
        XCTAssertNotNil(operation.completedAt)
    }

    func testShellCommandUsesSourceDirectoryAsWorkingDirectory() async throws {
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("dopus-cmd-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let actor = CommandEngineActor()
        let context = CommandContext(sourceDirectory: tempDir)
        let operation = try await actor.execute(
            .shell(template: "pwd", label: "PWD", openInTerminal: false),
            context: context
        )

        guard case .completed = operation.state else {
            return XCTFail("Expected completed state")
        }
        let expected = tempDir.resolvingSymlinksInPath().standardizedFileURL.path
        let actual = operation.output.first.map {
            URL(fileURLWithPath: $0).resolvingSymlinksInPath().standardizedFileURL.path
        }
        XCTAssertEqual(actual, expected)
    }

    func testPaneAndNavigateCommandsComplete() async throws {
        let actor = CommandEngineActor()
        let context = CommandContext(sourceDirectory: URL(fileURLWithPath: "/tmp"))

        let paneOp = try await actor.execute(.pane(.refreshOrNoopForTest), context: context)
        if case .completed = paneOp.state {} else {
            XCTFail("Expected pane op to be marked completed, got \(paneOp.state)")
        }

        let navOp = try await actor.execute(.navigate(path: "~/Documents"), context: context)
        if case .completed = navOp.state {} else {
            XCTFail("Expected navigate op to be marked completed, got \(navOp.state)")
        }
    }
}

private extension PaneCommand {
    static var refreshOrNoopForTest: PaneCommand { .selectAll }
}