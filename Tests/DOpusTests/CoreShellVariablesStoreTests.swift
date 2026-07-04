import XCTest
@testable import DOpusCore
import Foundation

@MainActor
final class CoreShellVariablesStoreTests: XCTestCase {

    private func makeSuite(_ name: String = UUID().uuidString) -> UserDefaults {
        let suite = UserDefaults(suiteName: "CoreShellVariablesStoreTests.\(name)")!
        suite.removePersistentDomain(forName: "CoreShellVariablesStoreTests.\(name)")
        return suite
    }

    func testSetAndReloadPersistsVariables() {
        let suiteName = UUID().uuidString
        let suite = UserDefaults(suiteName: "CoreShellVariablesStoreTests.\(suiteName)")!
        suite.removePersistentDomain(forName: "CoreShellVariablesStoreTests.\(suiteName)")

        let store = CoreShellVariablesStore(userDefaults: suite)
        store.set("EDITOR", to: "vim")
        store.set("GREP", to: "rg")

        let reloaded = CoreShellVariablesStore(userDefaults: suite)
        XCTAssertEqual(reloaded.variables["EDITOR"], "vim")
        XCTAssertEqual(reloaded.variables["GREP"], "rg")
    }

    func testRemoveVariable() {
        let suite = makeSuite()
        let store = CoreShellVariablesStore(userDefaults: suite)
        store.set("TEMP", to: "value")
        XCTAssertEqual(store.variables["TEMP"], "value")

        store.remove("TEMP")
        XCTAssertNil(store.variables["TEMP"])
    }
}
