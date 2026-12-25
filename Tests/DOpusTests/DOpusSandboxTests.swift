@testable import DOpusCore
import Foundation
import XCTest

final class DOpusSandboxTests: XCTestCase {
    func testSandboxDefaultsDisabledInNormalRuns() {
        if ProcessInfo.processInfo.environment["DOPUS_SANDBOX_MODE"] != "1" {
            XCTAssertFalse(DOpusSandbox.isEnabled)
            XCTAssertNil(DOpusSandbox.initialPath(forPaneLabel: "left"))
            XCTAssertNil(DOpusSandbox.initialPath(forPaneLabel: "right"))
        }
    }

    @MainActor
    func testPaneViewModelUsesExplicitInitialPathWithoutSavedLabel() {
        let tmp = FileManager.default.temporaryDirectory
            .appendingPathComponent("dopus-sandbox-vm-\(UUID().uuidString)", isDirectory: true)
        try? FileManager.default.createDirectory(at: tmp, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tmp) }

        let vm = PaneViewModel(
            initialPath: tmp.path,
            fileSystem: FileSystemActor(),
            paneLabel: "",
            restoreSavedPath: false
        )
        XCTAssertEqual(vm.currentURL.standardizedFileURL.path, tmp.standardizedFileURL.path)
    }
}
