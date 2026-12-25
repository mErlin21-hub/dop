import Foundation
import XCTest
@testable import DOpusCore

final class DOpusIPCTests: XCTestCase {

    func testUnixSocketRoundTripAndPermissions() async throws {
        let shortID = String(UUID().uuidString.prefix(8))
        let socketPath = "/tmp/dopus-ipc-\(shortID).sock"
        let server = DOpusIPCServer()

        try await server.start(socketPath: socketPath) { request in
            IPCResponse(
                id: request.id,
                ok: true,
                message: "pong:\(request.action)",
                data: ["echo": request.params["msg"] ?? ""]
            )
        }
        defer {
            Task { await server.stop() }
        }

        // Confirm socket file is restricted to owner (0600).
        let attrs = try FileManager.default.attributesOfItem(atPath: socketPath)
        let perms = (attrs[.posixPermissions] as? NSNumber)?.intValue
        XCTAssertEqual(perms, 0o600)

        let response = try DOpusIPCClient.send(
            IPCRequest(id: "req-1", action: "ping", params: ["msg": "hello"]),
            socketPath: socketPath
        )
        XCTAssertTrue(response.ok)
        XCTAssertEqual(response.id, "req-1")
        XCTAssertEqual(response.message, "pong:ping")
        XCTAssertEqual(response.data?["echo"], "hello")

        await server.stop()
        XCTAssertFalse(FileManager.default.fileExists(atPath: socketPath))
    }
}
