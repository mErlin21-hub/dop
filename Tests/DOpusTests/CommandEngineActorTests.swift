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

    func testMultiLineCommandChainingAndStopOnFailure() async throws {
        let actor = CommandEngineActor()
        let context = CommandContext(sourceDirectory: URL(fileURLWithPath: "/tmp"))

        let okOp = try await actor.execute(
            .shell(template: "# comment\nprintf 'one'\nprintf 'two'", label: "Chain OK", openInTerminal: false),
            context: context
        )
        guard case .completed = okOp.state else {
            return XCTFail("Expected chained op to complete, got \(okOp.state)")
        }
        XCTAssertEqual(okOp.output, ["one", "two"])

        let failOp = try await actor.execute(
            .shell(template: "printf 'before'\nexit 7\nprintf 'after'", label: "Chain Fail", openInTerminal: false),
            context: context
        )
        guard case .failed(let message) = failOp.state else {
            return XCTFail("Expected chained op to fail")
        }
        XCTAssertTrue(message.contains("Step 2"))
        XCTAssertEqual(failOp.output, ["before"])
    }
}

private extension PaneCommand {
    static var refreshOrNoopForTest: PaneCommand { .selectAll }
}