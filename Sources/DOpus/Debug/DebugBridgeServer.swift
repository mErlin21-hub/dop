import Foundation
import Network

struct DebugBridgeRequest: Decodable {
    let command: String
    let pane: String?
    let path: String?
    let max: Int?
}

struct DebugBridgeResponse: Encodable {
    let ok: Bool
    let message: String
    let state: [String: String]?
    let events: [String]?
}

@MainActor
final class DebugBridgeServer {
    static let shared = DebugBridgeServer()

    typealias StateProvider = () async -> [String: String]
    typealias CommandHandler = (DebugBridgeRequest) async -> String

    private var listener: NWListener?
    private let queue = DispatchQueue(label: "dopus.debug.bridge")

    private var stateProvider: StateProvider?
    private var commandHandler: CommandHandler?

    func configure(stateProvider: @escaping StateProvider, commandHandler: @escaping CommandHandler) {
        guard DebugRuntime.enabled else { return }
        self.stateProvider = stateProvider
        self.commandHandler = commandHandler
    }

    func start(port: UInt16 = 8787) async {
        guard DebugRuntime.enabled else { return }
        guard listener == nil else { return }

        do {
            let params = NWParameters.tcp
            params.allowLocalEndpointReuse = true
            let listener = try NWListener(using: params, on: NWEndpoint.Port(rawValue: port)!)

            listener.newConnectionHandler = { connection in
                Task { @MainActor in
                    self.handle(connection)
                }
            }

            listener.stateUpdateHandler = { state in
                Task {
                    let action: String
                    switch state {
                    case .ready:
                        action = "ready"
                    case .failed(let error):
                        action = "failed: \(error.localizedDescription)"
                    default:
                        action = "state"
                    }
                    await DebugEventLogger.shared.log(category: "debug-bridge", action: action)
                }
            }

            listener.start(queue: queue)
            self.listener = listener
            await DebugEventLogger.shared.log(category: "debug-bridge", action: "started", payload: ["port": String(port)])
        } catch {
            await DebugEventLogger.shared.log(category: "debug-bridge", action: "start-failed", payload: ["error": error.localizedDescription])
        }
    }

    func stop() async {
        guard DebugRuntime.enabled else { return }
        listener?.cancel()
        listener = nil
        await DebugEventLogger.shared.log(category: "debug-bridge", action: "stopped")
    }

    private func handle(_ connection: NWConnection) {
        connection.start(queue: queue)

        connection.receive(minimumIncompleteLength: 1, maximumLength: 32_768) { data, _, _, _ in
            Task { @MainActor in
                let response = await self.processRequestData(data)
                let payload = (try? JSONEncoder().encode(response)) ?? Data("{\"ok\":false,\"message\":\"encode failed\"}".utf8)
                connection.send(content: payload, completion: .contentProcessed { _ in
                    connection.cancel()
                })
            }
        }
    }

    private func processRequestData(_ data: Data?) async -> DebugBridgeResponse {
        guard DebugRuntime.enabled else {
            return DebugBridgeResponse(ok: false, message: "debug mode disabled", state: nil, events: nil)
        }

        guard let data,
              let request = try? JSONDecoder().decode(DebugBridgeRequest.self, from: data) else {
            return DebugBridgeResponse(ok: false, message: "invalid request", state: nil, events: nil)
        }

        switch request.command {
        case "dumpState":
            guard let stateProvider else {
                return DebugBridgeResponse(ok: false, message: "state provider unavailable", state: nil, events: nil)
            }
            let state = await stateProvider()
            return DebugBridgeResponse(ok: true, message: "ok", state: state, events: nil)

        case "tailLog":
            let maxLines = max(1, min(200, request.max ?? 25))
            let events = await DebugEventLogger.shared.recentEvents(maxLines: maxLines)
            return DebugBridgeResponse(ok: true, message: "ok", state: nil, events: events)

        default:
            guard let commandHandler else {
                return DebugBridgeResponse(ok: false, message: "command handler unavailable", state: nil, events: nil)
            }
            let message = await commandHandler(request)
            return DebugBridgeResponse(ok: true, message: message, state: nil, events: nil)
        }
    }
}
