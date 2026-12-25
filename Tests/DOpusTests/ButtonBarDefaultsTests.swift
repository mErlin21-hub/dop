import XCTest
@testable import DOpusCore

final class ButtonBarDefaultsTests: XCTestCase {
    func testDefaultGridHasExpectedDimensions() {
        let slots = ButtonBarDefaults.slots()

        XCTAssertEqual(slots.count, 4)
        XCTAssertTrue(slots.allSatisfy { $0.count == 10 })
    }

    func testDefaultsIncludeEveryBuiltInPaneCommand() {
        let commands = ButtonBarDefaults.slots()
            .flatMap { $0 }
            .compactMap { slot -> PaneCommand? in
                guard case let .pane(command)? = slot.userCommand else { return nil }
                return command
            }

        XCTAssertEqual(Set(commands.map(\.rawValue)), Set(PaneCommand.allCases.map(\.rawValue)))
    }

    func testDefaultsIncludeCommonFolderNavigation() {
        let destinations = ButtonBarDefaults.slots()
            .flatMap { $0 }
            .compactMap { slot -> String? in
                guard case let .navigate(path)? = slot.userCommand else { return nil }
                return path
            }

        XCTAssertEqual(
            Set(destinations),
            Set(["~", "~/Desktop", "~/Documents", "~/Downloads"].map {
                ($0 as NSString).expandingTildeInPath
            })
        )
    }

    func testDefaultsIncludeSafeShellExamples() {
        let shellCommands = ButtonBarDefaults.slots()
            .flatMap { $0 }
            .compactMap { slot -> (template: String, openInTerminal: Bool)? in
                guard case let .shell(template, _, openInTerminal)? = slot.userCommand else { return nil }
                return (template, openInTerminal)
            }

        XCTAssertEqual(shellCommands.count, 6)
        XCTAssertEqual(shellCommands.filter(\.openInTerminal).count, 1)
        XCTAssertTrue(shellCommands.contains { $0.template.contains("{s}") })
        XCTAssertTrue(shellCommands.contains { $0.template.contains("{p}") })
    }

    func testEveryConfiguredDefaultHasAColor() {
        let configuredSlots = ButtonBarDefaults.slots()
            .flatMap { $0 }
            .filter(\.hasAction)

        XCTAssertTrue(configuredSlots.allSatisfy { $0.colorHex != nil })
    }

    func testFunctionKeyCodesMapToExpectedButtonBarSlots() {
        let slots = ButtonBarDefaults.slots()
        let expected: [UInt16] = [122, 120, 99, 118, 96, 97, 98, 100, 101, 109]
        for (col, keyCode) in expected.enumerated() {
            XCTAssertEqual(ButtonBarDefaults.columnIndex(forKeyCode: keyCode), col)
        }
        XCTAssertNil(ButtonBarDefaults.columnIndex(forKeyCode: 53))

        // F3 -> View (quickLook)
        guard let f3Col = ButtonBarDefaults.columnIndex(forKeyCode: 99),
              case .pane(.quickLook)? = slots[0][f3Col].userCommand else {
            XCTFail("Expected F3 to map to .quickLook")
            return
        }

        // F8 -> Delete (moveToTrash)
        guard let f8Col = ButtonBarDefaults.columnIndex(forKeyCode: 100),
              case .pane(.moveToTrash)? = slots[0][f8Col].userCommand else {
            XCTFail("Expected F8 to map to .moveToTrash")
            return
        }
    }
}