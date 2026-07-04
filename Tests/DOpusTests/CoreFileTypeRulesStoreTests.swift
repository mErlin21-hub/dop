import XCTest
@testable import DOpusCore
import Foundation

@MainActor
final class CoreFileTypeRulesStoreTests: XCTestCase {

    private func makeSuite(_ name: String = UUID().uuidString) -> UserDefaults {
        let suite = UserDefaults(suiteName: "CoreFileTypeRulesStoreTests.\(name)")!
        suite.removePersistentDomain(forName: "CoreFileTypeRulesStoreTests.\(name)")
        return suite
    }

    func testAddExtensionRulePersists() {
        let suiteName = UUID().uuidString
        let suite = UserDefaults(suiteName: "CoreFileTypeRulesStoreTests.\(suiteName)")!
        suite.removePersistentDomain(forName: "CoreFileTypeRulesStoreTests.\(suiteName)")

        let store = CoreFileTypeRulesStore(userDefaults: suite)
        store.addExtensionRule(name: "Zip files", extension: "zip", action: .archive)

        XCTAssertEqual(store.rules.count, 1)

        let reloaded = CoreFileTypeRulesStore(userDefaults: suite)
        XCTAssertEqual(reloaded.rules.count, 1)
        XCTAssertEqual(reloaded.rules[0].name, "Zip files")

        guard case .hasExtension(let ext) = reloaded.rules[0].conditions.first else {
            XCTFail("Expected hasExtension condition")
            return
        }
        XCTAssertEqual(ext, "zip")
    }

    func testEnableDisableAndRemove() {
        let suite = makeSuite()
        let store = CoreFileTypeRulesStore(userDefaults: suite)
        store.addExtensionRule(name: "Text", extension: "txt", action: .quickLook)
        guard let id = store.rules.first?.id else {
            XCTFail("Expected rule id")
            return
        }

        store.setEnabled(id: id, enabled: false)
        XCTAssertEqual(store.rules.first?.isEnabled, false)

        store.remove(id: id)
        XCTAssertTrue(store.rules.isEmpty)
    }
}
