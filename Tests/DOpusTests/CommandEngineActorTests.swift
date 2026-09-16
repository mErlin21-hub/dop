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
}