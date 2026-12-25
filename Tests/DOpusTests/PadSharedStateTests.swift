import Foundation
import XCTest
@testable import DOpusCore

final class PadSharedStateTests: XCTestCase {

    func testSyncedSettingsRoundTripsNewPreferences() throws {
        let suiteName = "PadSharedStateTests.\(UUID().uuidString)"
        let suite = UserDefaults(suiteName: suiteName)!
        defer { suite.removePersistentDomain(forName: suiteName) }

        let settings = SyncedSettings(
            showHiddenFiles: true,
            showGitStatus: false,
            fileIconStyle: "thumbnails",
            showMenuBarExtra: true
        )
        settings.applyToDefaults(suite)

        let loaded = SyncedSettings.fromDefaults(suite)
        XCTAssertTrue(loaded.showHiddenFiles)
        XCTAssertFalse(loaded.showGitStatus)
        XCTAssertEqual(loaded.fileIconStyle, "thumbnails")
        XCTAssertTrue(loaded.showMenuBarExtra)
    }

    func testLegacySyncedSettingsDefaultsNewFields() throws {
        let legacyJSON = #"{ "showFavorites": true, "foldersFirst": false }"#.data(using: .utf8)!
        let decoded = try JSONDecoder().decode(SyncedSettings.self, from: legacyJSON)
        XCTAssertFalse(decoded.showHiddenFiles)
        XCTAssertTrue(decoded.showGitStatus)
        XCTAssertEqual(decoded.fileIconStyle, "sfSymbols")
        XCTAssertFalse(decoded.showMenuBarExtra)
    }
}
