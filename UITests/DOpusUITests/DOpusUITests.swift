import Foundation
import XCTest

final class DOpusUITests: XCTestCase {
    private var app: XCUIApplication!
    private var sandboxDir: URL!

    private var repoRoot: String {
        if let env = ProcessInfo.processInfo.environment["DOPUS_REPO_ROOT"],
           !env.isEmpty,
           !env.contains("$(") {
            return env
        }
        // Fallback: walk up from this source file (UITests/DOpusUITests/DOpusUITests.swift)
        return URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .path
    }

    private var appPath: String {
        if let env = ProcessInfo.processInfo.environment["DOPUS_TEST_APP"],
           !env.isEmpty,
           !env.contains("$(") {
            return env
        }
        return "/Applications/DOpus.app"
    }

    private func createFixtures(in root: URL) throws {
        let fm = FileManager.default
        let left = root.appendingPathComponent("left", isDirectory: true)
        let right = root.appendingPathComponent("right", isDirectory: true)
        let nested = left.appendingPathComponent("nested/alpha", isDirectory: true)
        try fm.createDirectory(at: nested, withIntermediateDirectories: true)
        try fm.createDirectory(at: right, withIntermediateDirectories: true)

        try "DOpus UI Test Fixture\nDOPUS_SANDBOX_NEEDLE_42\n"
            .data(using: .utf8)!
            .write(to: left.appendingPathComponent("readme.txt"))
        try "# Invented Notes\nUTF-8: café, naïve, 日本語.\n"
            .data(using: .utf8)!
            .write(to: left.appendingPathComponent("notes.md"))
        try "secret dotfile\n"
            .data(using: .utf8)!
            .write(to: left.appendingPathComponent(".hidden-secret"))
        try "alpha doc\n"
            .data(using: .utf8)!
            .write(to: nested.appendingPathComponent("doc1.txt"))
        try "only in right pane\n"
            .data(using: .utf8)!
            .write(to: right.appendingPathComponent("only-in-right.txt"))
    }

    override func setUpWithError() throws {
        continueAfterFailure = false

        let tmp = FileManager.default.temporaryDirectory
            .appendingPathComponent("dopus-xcuitest-\(UUID().uuidString)", isDirectory: true)
        sandboxDir = tmp
        try createFixtures(in: tmp)

        app = XCUIApplication(url: URL(fileURLWithPath: appPath))
        app.launchEnvironment = [
            "DOPUS_SANDBOX_MODE": "1",
            "DOPUS_SANDBOX_LEFT": tmp.appendingPathComponent("left").path,
            "DOPUS_SANDBOX_RIGHT": tmp.appendingPathComponent("right").path,
            "DOPUS_IPC_SOCKET": tmp.appendingPathComponent("dopus.sock").path
        ]
        app.launch()

        let window = app.windows.firstMatch
        XCTAssertTrue(window.waitForExistence(timeout: 10), "DOpus main window did not appear")
        app.activate()
    }

    override func tearDownWithError() throws {
        if let app, app.state != .notRunning {
            app.terminate()
        }
        if let sandboxDir {
            try? FileManager.default.removeItem(at: sandboxDir)
        }
    }

    // MARK: - Helpers

    private var mainWindow: XCUIElement { app.windows.firstMatch }
    private var leftTable: XCUIElement { mainWindow.outlines["pane.left.table"].firstMatch }
    private var rightTable: XCUIElement { mainWindow.outlines["pane.right.table"].firstMatch }

    private func rowPredicate(for name: String) -> NSPredicate {
        NSPredicate(format: "value BEGINSWITH %@ OR value == %@ OR label BEGINSWITH %@", "\(name),", name, "\(name),")
    }

    private func waitForFileRow(_ name: String, in table: XCUIElement? = nil, timeout: TimeInterval = 6) -> XCUIElement {
        let scope = table ?? leftTable
        let el = scope.staticTexts.matching(rowPredicate(for: name)).firstMatch
        _ = el.waitForExistence(timeout: timeout)
        return el
    }

    private func waitForFileRowToDisappear(_ name: String, in table: XCUIElement? = nil, timeout: TimeInterval = 5) {
        let scope = table ?? leftTable
        let query = scope.staticTexts.matching(rowPredicate(for: name))
        let gone = NSPredicate { _, _ in query.count == 0 }
        expectation(for: gone, evaluatedWith: nil)
        waitForExpectations(timeout: timeout)
    }

    // MARK: - Tests

    func testLaunchShowsDualPanesWithInventedFixtures() {
        XCTAssertTrue(leftTable.waitForExistence(timeout: 6), "Left pane table missing")
        XCTAssertTrue(rightTable.waitForExistence(timeout: 6), "Right pane table missing")
        XCTAssertTrue(waitForFileRow("readme.txt").exists, "Invented readme.txt fixture not visible in left pane")
        XCTAssertTrue(waitForFileRow("only-in-right.txt", in: rightTable).exists, "Invented only-in-right.txt missing in right pane")
    }

    func testQuickFilterNarrowsAndRestoresRows() {
        let filter = mainWindow.textFields["pane.left.quickFilter"].firstMatch
        XCTAssertTrue(filter.waitForExistence(timeout: 6), "Left quick filter missing")
        XCTAssertTrue(waitForFileRow("notes.md").exists, "notes.md not visible before filter")

        filter.click()
        filter.typeText("readme")

        XCTAssertTrue(waitForFileRow("readme.txt", timeout: 4).exists, "readme.txt should stay visible")
        waitForFileRowToDisappear("notes.md", timeout: 4)

        filter.typeKey("a", modifierFlags: .command)
        filter.typeKey(.delete, modifierFlags: [])

        XCTAssertTrue(waitForFileRow("notes.md", timeout: 4).exists, "notes.md should reappear after clearing filter")
    }

    func testSwitchPaneAndTabsWithKeyboard() {
        let switchButton = mainWindow.buttons["toolbar.switchPane"].firstMatch
        if switchButton.waitForExistence(timeout: 4) {
            switchButton.click()
        } else {
            app.typeKey(.tab, modifierFlags: [])
        }

        // Open new tab (⌘T) then close it (⌘W) — main window must stay open
        app.typeKey("t", modifierFlags: .command)
        sleep(1)
        app.typeKey("w", modifierFlags: .command)
        XCTAssertTrue(mainWindow.exists, "Closing extra tab should keep main window open")
    }

    func testToggleHiddenFilesWithShortcut() {
        XCTAssertTrue(leftTable.waitForExistence(timeout: 6))
        XCTAssertEqual(leftTable.staticTexts.matching(rowPredicate(for: ".hidden-secret")).count, 0, "Dotfile should be hidden initially")

        app.typeKey(".", modifierFlags: [.command, .shift])
        XCTAssertTrue(waitForFileRow(".hidden-secret", timeout: 5).exists, "⌘⇧. did not reveal .hidden-secret")

        app.typeKey(".", modifierFlags: [.command, .shift])
        waitForFileRowToDisappear(".hidden-secret", timeout: 5)
    }

    func testInAppHelpWindowOpensAndSearchesFunctions() {
        let helpMenu = app.menuBars.menuBarItems["Help"].firstMatch
        XCTAssertTrue(helpMenu.waitForExistence(timeout: 4), "Help menu missing")
        helpMenu.click()

        let helpItem = helpMenu.menuItems["DOpus Help"].firstMatch
        XCTAssertTrue(helpItem.waitForExistence(timeout: 4), "DOpus Help menu item missing")
        helpItem.click()

        let helpWin = app.windows["DOpus Help"].firstMatch
        XCTAssertTrue(helpWin.waitForExistence(timeout: 6), "Help window did not open")

        let searchField = helpWin.textFields["help.searchField"].firstMatch
        XCTAssertTrue(searchField.waitForExistence(timeout: 6), "Help search field did not appear")

        searchField.click()
        searchField.typeText("mcp")
        XCTAssertTrue(
            helpWin.staticTexts["Automation, CLI & AI (MCP)"].firstMatch.waitForExistence(timeout: 4),
            "MCP help section not matched"
        )
        XCTAssertTrue(
            helpWin.staticTexts["dopus_get_context"].firstMatch.waitForExistence(timeout: 4),
            "MCP tool reference missing in Help"
        )

        searchField.typeKey("a", modifierFlags: .command)
        searchField.typeKey(.delete, modifierFlags: [])
        searchField.typeText("chmod")
        XCTAssertTrue(
            helpWin.staticTexts["Batch Rename, Compare & Info"].firstMatch.waitForExistence(timeout: 4),
            "Power tools help section not matched for chmod"
        )

        helpWin.typeKey("w", modifierFlags: .command)
    }

    func testSettingsWindowOpensAndNavigatesSections() {
        app.typeKey(",", modifierFlags: .command)

        let settingsWin = app.windows["DOpus Settings"].firstMatch
        let win = settingsWin.waitForExistence(timeout: 4) ? settingsWin : app.windows.element(boundBy: 0)
        XCTAssertTrue(
            win.staticTexts["Appearance"].firstMatch.waitForExistence(timeout: 6),
            "Settings window did not open"
        )

        for section in ["Appearance", "Transfers", "Shortcuts", "File Types", "Scripting"] {
            let item = win.staticTexts[section].firstMatch
            if item.waitForExistence(timeout: 3) {
                item.click()
            }
        }

        win.typeKey("w", modifierFlags: .command)
    }

    func testCompareSheetOpensFromToolbarAndDismisses() {
        let compareBtn = mainWindow.buttons["toolbar.compare"].firstMatch
        if compareBtn.waitForExistence(timeout: 4) {
            compareBtn.click()
        } else {
            app.typeKey("d", modifierFlags: .command)
        }

        XCTAssertTrue(
            mainWindow.staticTexts["Compare & Sync Panes"].firstMatch.waitForExistence(timeout: 6),
            "Compare & Sync sheet did not open"
        )

        let closeBtn = mainWindow.buttons["Close"].firstMatch
        if closeBtn.exists {
            closeBtn.click()
        } else {
            app.typeKey(.escape, modifierFlags: [])
        }
    }

    func testGetInfoSheetOpensWithCmdIAndDismisses() {
        let readme = waitForFileRow("readme.txt")
        XCTAssertTrue(readme.exists, "readme.txt not found")
        readme.click()

        app.typeKey("i", modifierFlags: .command)
        let sheet = mainWindow.sheets.firstMatch
        XCTAssertTrue(sheet.waitForExistence(timeout: 6), "Get Info sheet did not open")
        XCTAssertTrue(
            sheet.staticTexts["Extended Attributes (xattr)"].firstMatch.waitForExistence(timeout: 4)
                || sheet.buttons["Copy Path"].firstMatch.exists,
            "Get Info content did not load"
        )

        let closeBtn = sheet.buttons["Close"].firstMatch
        if closeBtn.exists {
            closeBtn.click()
        } else {
            app.typeKey(.escape, modifierFlags: [])
        }
    }

    func testCopyTransferFromLeftToRightViaButtonBar() throws {
        let notes = waitForFileRow("notes.md")
        XCTAssertTrue(notes.exists, "notes.md not visible in left pane")
        notes.click()

        let copyPredicate = NSPredicate(format: "label CONTAINS %@ OR title CONTAINS %@", "Copy", "Copy")
        let copyBtn = mainWindow.buttons.matching(copyPredicate).firstMatch
        XCTAssertTrue(copyBtn.waitForExistence(timeout: 4), "Copy button missing from button bar")
        copyBtn.click()

        let src = sandboxDir.appendingPathComponent("left/notes.md")
        let dst = sandboxDir.appendingPathComponent("right/notes.md")
        let deadline = Date().addingTimeInterval(6)
        while Date() < deadline && !FileManager.default.fileExists(atPath: dst.path) {
            Thread.sleep(forTimeInterval: 0.1)
        }

        XCTAssertTrue(FileManager.default.fileExists(atPath: dst.path), "notes.md was not copied to right pane")
        XCTAssertEqual(try Data(contentsOf: src), try Data(contentsOf: dst))
    }
}
