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

        let isScreenshotRun = ProcessInfo.processInfo.environment["DOPUS_CAPTURE_SCREENSHOTS"] == "1"
        let leftPath: String
        let rightPath: String
        if isScreenshotRun {
            let (l, r) = try createScreenshotFixtures(in: tmp)
            leftPath = l.path
            rightPath = r.path
        } else {
            try createFixtures(in: tmp)
            leftPath = tmp.appendingPathComponent("left").path
            rightPath = tmp.appendingPathComponent("right").path
        }

        app = XCUIApplication(url: URL(fileURLWithPath: appPath))
        app.launchArguments = ["-ApplePersistenceIgnoreState", "YES"]
        if isScreenshotRun {
            app.launchArguments += ["-settings.showFavorites", "YES", "-settings.buttonBarRows", "4"]
        }
        app.launchEnvironment = [
            "DOPUS_SANDBOX_MODE": "1",
            "DOPUS_SANDBOX_LEFT": leftPath,
            "DOPUS_SANDBOX_RIGHT": rightPath,
            "DOPUS_IPC_SOCKET": tmp.appendingPathComponent("dopus.sock").path
        ]
        app.launch()

        XCTAssertTrue(mainWindow.waitForExistence(timeout: 12), "DOpus main window did not appear")
        app.activate()
    }

    private func createScreenshotFixtures(in root: URL) throws -> (left: URL, right: URL) {
        let fm = FileManager.default
        let left = root.appendingPathComponent("left/DOpus-Demo", isDirectory: true)
        let right = root.appendingPathComponent("right/Releases", isDirectory: true)
        try fm.createDirectory(at: left.appendingPathComponent("Sources/Core"), withIntermediateDirectories: true)
        try fm.createDirectory(at: left.appendingPathComponent("Tests"), withIntermediateDirectories: true)
        try fm.createDirectory(at: left.appendingPathComponent("Resources"), withIntermediateDirectories: true)
        try fm.createDirectory(at: left.appendingPathComponent("docs"), withIntermediateDirectories: true)
        try fm.createDirectory(at: right.appendingPathComponent("Sources/Core"), withIntermediateDirectories: true)
        try fm.createDirectory(at: right.appendingPathComponent("docs"), withIntermediateDirectories: true)

        let readmeLeft = left.appendingPathComponent("README.md")
        try """
        # DOpus Demo Project

        Native Swift 6 dual-pane file manager for macOS.

        ## Highlights
        - Dual panes with tabs and Favorites sidebar
        - Streaming 1 MB chunked copy/move with SHA-256 verification
        - Batch Multi-Rename, Compare & Sync, Side-by-Side Diff
        - Companion CLI and 9-tool MCP server for AI agents
        """.data(using: .utf8)!.write(to: readmeLeft)

        try """
        # DOpus Demo Project

        Native Swift 6 dual-pane file manager for macOS.

        ## Highlights
        - Dual panes with tabs, Hotlist (⌘J), and Branch View (⌘⇧B)
        - Streaming copy/move with SHA-256 verification & speed limit
        - Writable .zip archives, Compare & Sync, Side-by-Side Diff
        - Companion CLI, AppleScript, and 9-tool MCP server
        - Split & Combine files with manifest verification
        """.data(using: .utf8)!.write(to: right.appendingPathComponent("README.md"))

        try "// swift-tools-version: 6.0\nimport PackageDescription\n"
            .data(using: .utf8)!.write(to: left.appendingPathComponent("Package.swift"))
        try "// Engine v1\n".data(using: .utf8)!.write(to: left.appendingPathComponent("Sources/Core/Engine.swift"))
        try "// Engine v2\n".data(using: .utf8)!.write(to: right.appendingPathComponent("Sources/Core/Engine.swift"))
        try "# Changelog\n\n## [0.9.5]\n- MCP Server & CLI\n"
            .data(using: .utf8)!.write(to: left.appendingPathComponent("CHANGELOG.md"))
        try Data(repeating: 0xAB, count: 48_120).write(to: left.appendingPathComponent("AppIcon.png"))
        try Data(repeating: 0xCD, count: 124_800).write(to: left.appendingPathComponent("Archive.zip"))
        try? (left.appendingPathComponent("Package.swift") as NSURL).setResourceValue(["Green"], forKey: .tagNamesKey)
        try? (left.appendingPathComponent("CHANGELOG.md") as NSURL).setResourceValue(["Blue"], forKey: .tagNamesKey)
        try? (left.appendingPathComponent("Archive.zip") as NSURL).setResourceValue(["Orange"], forKey: .tagNamesKey)
        try "Release notes for v0.9.5\n".data(using: .utf8)!.write(to: right.appendingPathComponent("ReleaseNotes.md"))
        try Data(repeating: 0xEF, count: 5_760_000).write(to: right.appendingPathComponent("DOpus-0.9.5.dmg"))
        return (left, right)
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

    private var mainWindow: XCUIElement { app.windows["main"].firstMatch }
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
        let initiallyVisible = leftTable.staticTexts.matching(rowPredicate(for: ".hidden-secret")).count > 0

        app.typeKey(".", modifierFlags: [.command, .shift])
        if initiallyVisible {
            waitForFileRowToDisappear(".hidden-secret", timeout: 5)
        } else {
            XCTAssertTrue(waitForFileRow(".hidden-secret", timeout: 5).exists, "⌘⇧. did not reveal .hidden-secret")
        }

        // Restore original preference state
        app.typeKey(".", modifierFlags: [.command, .shift])
        if initiallyVisible {
            XCTAssertTrue(waitForFileRow(".hidden-secret", timeout: 5).exists, "⌘⇧. did not restore .hidden-secret")
        } else {
            waitForFileRowToDisappear(".hidden-secret", timeout: 5)
        }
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

    func testRightClickRenameAndCancel() {
        let fm = FileManager.default

        // 1. Right-click Rename in active left pane (verifies stem auto-selection keeps ".md")
        let notes = waitForFileRow("notes.md")
        XCTAssertTrue(notes.exists, "notes.md not visible in left pane")
        notes.rightClick()

        let renameItem = app.menuItems["Rename"].firstMatch
        XCTAssertTrue(renameItem.waitForExistence(timeout: 5), "Rename context menu item missing")
        renameItem.click()

        let leftField = mainWindow.textFields["pane.left.inlineRenameField"].firstMatch
        XCTAssertTrue(leftField.waitForExistence(timeout: 5), "Inline rename field did not appear in left pane")
        leftField.typeText("renamed-notes" + XCUIKeyboardKey.return.rawValue)

        let oldLeft = sandboxDir.appendingPathComponent("left/notes.md")
        let newLeft = sandboxDir.appendingPathComponent("left/renamed-notes.md")
        let leftDeadline = Date().addingTimeInterval(6)
        while Date() < leftDeadline && !fm.fileExists(atPath: newLeft.path) {
            Thread.sleep(forTimeInterval: 0.1)
        }
        XCTAssertTrue(fm.fileExists(atPath: newLeft.path), "renamed-notes.md was not created on disk")
        XCTAssertFalse(fm.fileExists(atPath: oldLeft.path), "notes.md should no longer exist after rename")
        XCTAssertTrue(waitForFileRow("renamed-notes.md", timeout: 5).exists, "renamed-notes.md row missing in left pane")

        // 2. Right-click Rename then Escape cancels without modifying disk
        let renamedRow = waitForFileRow("renamed-notes.md")
        renamedRow.rightClick()
        let cancelRenameItem = app.menuItems["Rename"].firstMatch
        XCTAssertTrue(cancelRenameItem.waitForExistence(timeout: 5), "Rename menu item missing on cancel check")
        cancelRenameItem.click()

        let cancelField = mainWindow.textFields["pane.left.inlineRenameField"].firstMatch
        XCTAssertTrue(cancelField.waitForExistence(timeout: 5), "Inline rename field did not appear for cancel test")
        cancelField.typeText("should-cancel")
        cancelField.typeKey(.escape, modifierFlags: [])
        Thread.sleep(forTimeInterval: 0.4)
        XCTAssertTrue(fm.fileExists(atPath: newLeft.path), "Escape should keep renamed-notes.md")
        XCTAssertFalse(fm.fileExists(atPath: sandboxDir.appendingPathComponent("left/should-cancel.md").path))

        // 3. Right-click Rename in inactive right pane (verifies focus handoff does not steal edit)
        let rightRow = waitForFileRow("only-in-right.txt", in: rightTable)
        XCTAssertTrue(rightRow.exists, "only-in-right.txt not visible in right pane")
        rightRow.rightClick()

        let rightRenameItem = app.menuItems["Rename"].firstMatch
        XCTAssertTrue(rightRenameItem.waitForExistence(timeout: 5), "Rename context menu item missing in right pane")
        rightRenameItem.click()

        let rightField = mainWindow.textFields["pane.right.inlineRenameField"].firstMatch
        XCTAssertTrue(rightField.waitForExistence(timeout: 5), "Inline rename field did not appear in right pane")
        rightField.typeText("right-renamed" + XCUIKeyboardKey.return.rawValue)

        let oldRight = sandboxDir.appendingPathComponent("right/only-in-right.txt")
        let newRight = sandboxDir.appendingPathComponent("right/right-renamed.txt")
        let rightDeadline = Date().addingTimeInterval(6)
        while Date() < rightDeadline && !fm.fileExists(atPath: newRight.path) {
            Thread.sleep(forTimeInterval: 0.1)
        }
        XCTAssertTrue(fm.fileExists(atPath: newRight.path), "right-renamed.txt was not created on disk")
        XCTAssertFalse(fm.fileExists(atPath: oldRight.path), "only-in-right.txt should no longer exist after rename")
        XCTAssertTrue(waitForFileRow("right-renamed.txt", in: rightTable, timeout: 5).exists, "right-renamed.txt row missing in right pane")
    }

    func testCaptureGitHubScreenshots() throws {
        guard ProcessInfo.processInfo.environment["DOPUS_CAPTURE_SCREENSHOTS"] == "1" else {
            return
        }

        let fm = FileManager.default
        let win = mainWindow
        XCTAssertTrue(leftTable.waitForExistence(timeout: 8), "Left table did not appear")
        let readmeEl = waitForFileRow("README.md", timeout: 8)
        XCTAssertTrue(readmeEl.exists, "README.md not visible in showcase fixture")
        readmeEl.click()
        sleep(1)

        let outDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("dopus-gh-pngs", isDirectory: true)
        try? fm.createDirectory(at: outDir, withIntermediateDirectories: true)

        func save(_ name: String) throws {
            let shot = win.screenshot()
            let dest = outDir.appendingPathComponent(name)
            try shot.pngRepresentation.write(to: dest)
            print("SCREENSHOT_PATH=\(name)=\(dest.path)")
        }

        // 1. Main dual-pane view
        try save("screenshot-main.png")

        // 2. Compare & Sync Panes sheet (with Subfolders / Mirror / Diff)
        let compareBtn = win.buttons["toolbar.compare"].firstMatch
        if compareBtn.waitForExistence(timeout: 4) {
            compareBtn.click()
        } else {
            app.typeKey("d", modifierFlags: .command)
        }
        XCTAssertTrue(win.staticTexts["Compare & Sync Panes"].firstMatch.waitForExistence(timeout: 6))
        let subToggle = win.checkBoxes["Subfolders"].firstMatch
        if subToggle.waitForExistence(timeout: 3) {
            subToggle.click()
            sleep(1)
        }
        try save("screenshot-compare.png")

        // 3. Side-by-Side Text Diff sheet (from Compare sheet's Diff button on README.md)
        let diffByExact = win.buttons["Diff README.md"].firstMatch
        let diffByPrefix = win.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Diff ")).firstMatch
        let diffBtn = diffByExact.waitForExistence(timeout: 3) ? diffByExact : diffByPrefix
        if diffBtn.waitForExistence(timeout: 4) {
            diffBtn.click()
            sleep(1)
            try save("screenshot-diff.png")
            let diffClose = win.sheets.firstMatch.buttons["Close"].firstMatch
            if diffClose.exists { diffClose.click() } else { app.typeKey(.escape, modifierFlags: []) }
            sleep(1)
        }

        let compareClose = win.buttons["Close"].firstMatch
        if compareClose.exists { compareClose.click() } else { app.typeKey(.escape, modifierFlags: []) }
        sleep(1)

        // 4. Get Info Inspector sheet (with SHA-256 & MD5 computed)
        readmeEl.click()
        app.typeKey("i", modifierFlags: .command)
        let inspector = win.sheets.firstMatch
        XCTAssertTrue(inspector.waitForExistence(timeout: 6))
        let calcBtn = inspector.buttons["Calculate SHA-256 & MD5"].firstMatch
        if calcBtn.waitForExistence(timeout: 4) {
            calcBtn.click()
            sleep(1)
        }
        try save("screenshot-inspector.png")
        let inspClose = inspector.buttons["Close"].firstMatch
        if inspClose.exists { inspClose.click() } else { app.typeKey(.escape, modifierFlags: []) }
    }
}
