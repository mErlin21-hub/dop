import XCTest
@testable import DOpusCore
import Foundation
import UniformTypeIdentifiers

final class ParameterExpanderTests: XCTestCase {

    // MARK: - Helpers

    private func makeEntry(_ path: String, isDirectory: Bool = false) -> FileEntry {
        FileEntry(
            url: URL(fileURLWithPath: path),
            isDirectory: isDirectory,
            size: 0,
            modificationDate: nil
        )
    }

    private func context(
        selected: [FileEntry] = [],
        source: String = "/tmp/source",
        destination: String? = nil,
        variables: [String: String] = [:]
    ) -> ExpansionContext {
        ExpansionContext(
            selectedEntries: selected,
            sourceDirectory: URL(fileURLWithPath: source),
            destinationDirectory: destination.map { URL(fileURLWithPath: $0) },
            variables: variables
        )
    }

    // MARK: - Single-file tokens

    func testExpandFilenameToken() throws {
        let ctx = context(selected: [makeEntry("/tmp/source/report.pdf")])
        let result = try ParameterExpander.expand(template: "open {f}", context: ctx)
        XCTAssertEqual(result, "open report.pdf")
    }

    func testExpandPathToken() throws {
        let ctx = context(selected: [makeEntry("/tmp/source/report.pdf")])
        let result = try ParameterExpander.expand(template: "cat {p}", context: ctx)
        XCTAssertEqual(result, "cat /tmp/source/report.pdf")
    }

    func testExpandExtensionAndBasename() throws {
        let ctx = context(selected: [makeEntry("/tmp/source/report.pdf")])
        XCTAssertEqual(try ParameterExpander.expand(template: "{e}", context: ctx), ".pdf")
        XCTAssertEqual(try ParameterExpander.expand(template: "{b}", context: ctx), "report")
    }

    func testExpandBasenameWithoutExtension() throws {
        let ctx = context(selected: [makeEntry("/tmp/source/Makefile")])
        XCTAssertEqual(try ParameterExpander.expand(template: "{b}", context: ctx), "Makefile")
        XCTAssertEqual(try ParameterExpander.expand(template: "{e}", context: ctx), "")
    }

    // MARK: - Multi-file tokens

    func testExpandAllFilenamesQuoted() throws {
        let ctx = context(selected: [
            makeEntry("/tmp/source/a.txt"),
            makeEntry("/tmp/source/b.txt")
        ])
        let result = try ParameterExpander.expand(template: "zip {F}", context: ctx)
        XCTAssertEqual(result, "zip \"a.txt\" \"b.txt\"")
    }

    func testExpandAllPathsQuoted() throws {
        let ctx = context(selected: [
            makeEntry("/tmp/source/a.txt"),
            makeEntry("/tmp/source/b.txt")
        ])
        let result = try ParameterExpander.expand(template: "rm {P}", context: ctx)
        XCTAssertEqual(result, "rm \"/tmp/source/a.txt\" \"/tmp/source/b.txt\"")
    }

    // MARK: - Directory tokens

    func testExpandSourceAndDestination() throws {
        let ctx = context(source: "/tmp/src", destination: "/tmp/dst")
        XCTAssertEqual(try ParameterExpander.expand(template: "{s}", context: ctx), "/tmp/src")
        XCTAssertEqual(try ParameterExpander.expand(template: "{d}", context: ctx), "/tmp/dst")
    }

    func testExpandSourceFolderName() throws {
        let ctx = context(source: "/Users/me/Projects/DOP")
        XCTAssertEqual(try ParameterExpander.expand(template: "{n}", context: ctx), "DOP")
    }

    // MARK: - Variables

    func testExpandUserVariable() throws {
        let ctx = context(variables: ["editor": "vim"])
        let result = try ParameterExpander.expand(template: "{v:editor} {f}", context: ctx)
        XCTAssertEqual(result, "vim ")
    }

    func testUnknownVariableExpandsToEmpty() throws {
        let ctx = context(variables: [:])
        XCTAssertEqual(try ParameterExpander.expand(template: "{v:missing}", context: ctx), "")
    }

    // MARK: - Empty selection

    func testEmptySelectionYieldsEmptyTokens() throws {
        let ctx = context(selected: [])
        XCTAssertEqual(try ParameterExpander.expand(template: "[{f}]", context: ctx), "[]")
        XCTAssertEqual(try ParameterExpander.expand(template: "[{F}]", context: ctx), "[]")
        XCTAssertEqual(try ParameterExpander.expand(template: "[{e}]", context: ctx), "[]")
    }

    // MARK: - Escaping and unknown tokens

    func testEscapedBraces() throws {
        let ctx = context()
        XCTAssertEqual(try ParameterExpander.expand(template: "{{literal}}", context: ctx), "{literal}")
    }

    func testUnknownTokenIsPreserved() throws {
        let ctx = context()
        XCTAssertEqual(try ParameterExpander.expand(template: "{zzz}", context: ctx), "{zzz}")
    }

    func testTemplateWithoutTokensIsUnchanged() throws {
        let ctx = context()
        XCTAssertEqual(try ParameterExpander.expand(template: "plain text", context: ctx), "plain text")
    }

    func testHomeTokenExpands() throws {
        let ctx = context()
        let expanded = try ParameterExpander.expand(template: "{~}", context: ctx)
        XCTAssertEqual(expanded, FileManager.default.homeDirectoryForCurrentUser.path)
    }

    func testTripleBracesExpandEscapedBraceAroundToken() throws {
        let ctx = context(selected: [makeEntry("/tmp/source/report.pdf")])
        XCTAssertEqual(try ParameterExpander.expand(template: "{{{f}}}", context: ctx), "{report.pdf}")
    }

    func testNoSecondOrderExpansion() throws {
        let ctx = context(
            selected: [makeEntry("/tmp/source/{d}.txt")],
            destination: "/tmp/DEST"
        )
        XCTAssertEqual(try ParameterExpander.expand(template: "{f}", context: ctx), "{d}.txt")
    }

    func testDoubleQuoteEscapingInMultiFileTokens() throws {
        let ctx = context(selected: [
            makeEntry("/tmp/source/a\"$b.txt")
        ])
        XCTAssertEqual(
            try ParameterExpander.expand(template: "{F}", context: ctx),
            "\"a\\\"\\$b.txt\""
        )
    }

    func testPromptTokensExtractionAndExpansion() throws {
        let template = "echo {{r:ignored}} {r} {r:Target Name} {r:Target Name}"
        let tokens = ParameterExpander.promptTokens(in: template)
        XCTAssertEqual(tokens, [
            PromptToken(raw: "{r}", prompt: "Enter value"),
            PromptToken(raw: "{r:Target Name}", prompt: "Target Name")
        ])

        let ctx = ExpansionContext(
            sourceDirectory: URL(fileURLWithPath: "/tmp"),
            promptResponses: [
                "{r}": "first",
                "{r:Target Name}": "report"
            ]
        )
        let expanded = try ParameterExpander.expand(template: template, context: ctx)
        XCTAssertEqual(expanded, "echo {r:ignored} first report report")
    }

    // MARK: - Shell escaping

    func testShellEscapeQuotesUnquotedMetacharacters() throws {
        let ctx = context(selected: [
            makeEntry("/tmp/src/my file; $(id) `uname`.txt")
        ])
        let result = try ParameterExpander.expand(
            template: "cat {p}",
            context: ctx,
            shellEscape: true
        )
        XCTAssertEqual(result, "cat '/tmp/src/my file; $(id) `uname`.txt'")
    }

    func testShellEscapeInsideDoubleQuotesEscapesSpecialChars() throws {
        let ctx = context(selected: [
            makeEntry("/tmp/src/a\"$b`c\\d.txt")
        ])
        let result = try ParameterExpander.expand(
            template: "echo \"{f}\"",
            context: ctx,
            shellEscape: true
        )
        XCTAssertEqual(result, "echo \"a\\\"\\$b\\`c\\\\d.txt\"")
    }

    func testShellEscapeDoesNotDoubleQuoteMultiFileTokens() throws {
        let ctx = context(selected: [
            makeEntry("/tmp/src/one two.txt"),
            makeEntry("/tmp/src/three.txt")
        ])
        let result = try ParameterExpander.expand(
            template: "zip {F} {P}",
            context: ctx,
            shellEscape: true
        )
        XCTAssertEqual(
            result,
            "zip \"one two.txt\" \"three.txt\" \"/tmp/src/one two.txt\" \"/tmp/src/three.txt\""
        )
    }
}
