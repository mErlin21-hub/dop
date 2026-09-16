import XCTest
@testable import DOpusCore

final class DebugRuntimeTests: XCTestCase {
    func testDebugRuntimeIsDisabledByDefault() {
        XCTAssertFalse(DebugRuntime.enabled)
    }
}