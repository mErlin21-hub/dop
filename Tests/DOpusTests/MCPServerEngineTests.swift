import Foundation
import XCTest
@testable import DOpusCore

final class MCPServerEngineTests: XCTestCase {

    private func decodeJSON(_ string: String?) throws -> [String: Any] {
        guard let string, let data = string.data(using: .utf8),
              let obj = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw NSError(domain: "Test", code: 1, userInfo: [NSLocalizedDescriptionKey: "Invalid JSON"])
        }
        return obj
    }

    func testInitializeAndToolsList() async throws {
        let engine = MCPServerEngine(socketPath: "/tmp/dopus-unused-\(UUID().uuidString.prefix(6)).sock")

        let initRaw = await engine.handleMessage(#"{"jsonrpc":"2.0","id":1,"method":"initialize","params":{}}"#)
        let initObj = try decodeJSON(initRaw)
        let initResult = initObj["result"] as? [String: Any]
        XCTAssertEqual(initResult?["protocolVersion"] as? String, MCPServerEngine.protocolVersion)

        // Notifications return nil.
        let notif = await engine.handleMessage(#"{"jsonrpc":"2.0","method":"notifications/initialized"}"#)
        XCTAssertNil(notif)

        let listRaw = await engine.handleMessage(#"{"jsonrpc":"2.0","id":2,"method":"tools/list"}"#)
        let listObj = try decodeJSON(listRaw)
        let listResult = listObj["result"] as? [String: Any]
        let tools = listResult?["tools"] as? [[String: Any]] ?? []
        let names = Set(tools.compactMap { $0["name"] as? String })

        XCTAssertEqual(tools.count, 9)
        XCTAssertTrue(names.contains("dopus_get_context"))
        XCTAssertTrue(names.contains("dopus_inspect"))
        XCTAssertTrue(names.contains("dopus_compare"))
        XCTAssertTrue(names.contains("dopus_batch_rename_preview"))
        XCTAssertTrue(names.contains("dopus_transfer"))
    }

    func testInspectCompareRenamePreviewAndArchiveTools() async throws {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("DOpusMCP-\(UUID().uuidString)", isDirectory: true)
        let left = dir.appendingPathComponent("L", isDirectory: true)
        let right = dir.appendingPathComponent("R", isDirectory: true)
        try FileManager.default.createDirectory(at: left, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: right, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }

        let fileA = left.appendingPathComponent("hello.txt")
        try Data("hello".utf8).write(to: fileA)

        let engine = MCPServerEngine(socketPath: "/tmp/dopus-unused-\(UUID().uuidString.prefix(6)).sock")

        // dopus_inspect with hashes
        let inspectReq = #"{"jsonrpc":"2.0","id":3,"method":"tools/call","params":{"name":"dopus_inspect","arguments":{"path":"\#(fileA.path)","hashes":true}}}"#
        let inspectResp = try decodeJSON(await engine.handleMessage(inspectReq))
        let inspectContent = ((inspectResp["result"] as? [String: Any])?["content"] as? [[String: Any]])?.first?["text"] as? String ?? ""
        XCTAssertTrue(inspectContent.contains("2cf24dba5fb0a30e26e83b2ac5b9e29e1b161e5c1fa7425e73043362938b9824"))

        // dopus_compare
        let compareReq = #"{"jsonrpc":"2.0","id":4,"method":"tools/call","params":{"name":"dopus_compare","arguments":{"left":"\#(left.path)","right":"\#(right.path)"}}}"#
        let compareResp = try decodeJSON(await engine.handleMessage(compareReq))
        let compareText = ((compareResp["result"] as? [String: Any])?["content"] as? [[String: Any]])?.first?["text"] as? String ?? ""
        XCTAssertTrue(compareText.contains("leftOnly"))

        // dopus_batch_rename_preview
        let renameReq = #"{"jsonrpc":"2.0","id":5,"method":"tools/call","params":{"name":"dopus_batch_rename_preview","arguments":{"paths":["\#(fileA.path)"],"prefix":"new_"}}}"#
        let renameResp = try decodeJSON(await engine.handleMessage(renameReq))
        let renameText = ((renameResp["result"] as? [String: Any])?["content"] as? [[String: Any]])?.first?["text"] as? String ?? ""
        XCTAssertTrue(renameText.contains("new_hello.txt"))

        // Unknown tool returns isError = true
        let unknownReq = #"{"jsonrpc":"2.0","id":6,"method":"tools/call","params":{"name":"nope_tool","arguments":{}}}"#
        let unknownResp = try decodeJSON(await engine.handleMessage(unknownReq))
        XCTAssertEqual((unknownResp["result"] as? [String: Any])?["isError"] as? Bool, true)
    }
}
