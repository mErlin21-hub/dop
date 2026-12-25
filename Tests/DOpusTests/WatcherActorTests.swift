import Foundation
import XCTest
@testable import DOpusCore

final class WatcherActorTests: XCTestCase {

    func testWatcherFiresOnCreateAndStopsCleanly() async throws {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("dopus-watch-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }

        let watcher = WatcherActor()
        let eventFired = expectation(description: "Directory change event fired")
        eventFired.assertForOverFulfill = false

        await watcher.watch(dir) {
            eventFired.fulfill()
        }

        // Trigger a vnode write event on the directory.
        try Data("hello".utf8).write(to: dir.appendingPathComponent("trigger.txt"))
        await fulfillment(of: [eventFired], timeout: 3.0)

        await watcher.stop()
    }
}
