import XCTest
@testable import DOpusCore

@MainActor
final class OperationsQueueTests: XCTestCase {

    func testCancelledOperationCannotBeOverwrittenByLaterUpdate() {
        let queue = OperationsQueue()
        var op = FileOperation(kind: .copy, description: "test")
        op.state = .running
        queue.add(op)

        queue.cancel(id: op.id)
        queue.update(id: op.id) {
            $0.state = .completed
            $0.progress = 1.0
        }

        if case .cancelled = queue.operations.first?.state {
            // expected
        } else {
            XCTFail("Expected cancelled state to remain terminal")
        }
    }

    func testFailedOperationIsNotAutoDismissed() async {
        let queue = OperationsQueue()
        var op = FileOperation(kind: .copy, description: "fail")
        op.state = .running
        queue.add(op)

        queue.update(id: op.id) {
            $0.state = .failed("disk full")
            $0.completedAt = Date()
        }

        try? await Task.sleep(for: .milliseconds(100))
        XCTAssertEqual(queue.operations.count, 1)
        if case .failed(let msg) = queue.operations.first?.state {
            XCTAssertEqual(msg, "disk full")
        } else {
            XCTFail("Expected failed operation to stay in queue")
        }
    }

    func testDismissCancelsRunningTask() async {
        let queue = OperationsQueue()
        var op = FileOperation(kind: .copy, description: "dismiss-running")
        op.state = .running
        queue.add(op)

        let task = Task<Void, Never> {
            try? await Task.sleep(for: .seconds(60))
        }
        queue.register(id: op.id, task: task)
        queue.dismiss(id: op.id)

        XCTAssertTrue(queue.isEmpty)
        XCTAssertTrue(task.isCancelled)
    }
}
