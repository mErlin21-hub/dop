import Foundation

actor DebugEventLogger {
    static let shared = DebugEventLogger()

    private let iso8601 = ISO8601DateFormatter()

    private let logURL: URL

    init() {
        self.logURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("dopus-debug-events.jsonl")
    }

    func log(category: String, action: String, payload: [String: String] = [:]) async {
        guard DebugRuntime.enabled else { return }

        var event: [String: Any] = [
            "ts": iso8601.string(from: Date()),
            "category": category,
            "action": action
        ]

        if !payload.isEmpty {
            event["payload"] = payload
        }

        guard let data = try? JSONSerialization.data(withJSONObject: event, options: []) else {
            return
        }

        appendLine(data)
    }

    func recentEvents(maxLines: Int) async -> [String] {
        guard DebugRuntime.enabled else { return [] }

        guard maxLines > 0,
              let data = try? Data(contentsOf: logURL),
              let text = String(data: data, encoding: .utf8) else {
            return []
        }

        return text
            .split(separator: "\n", omittingEmptySubsequences: true)
            .suffix(maxLines)
            .map(String.init)
    }

    func logPath() -> String {
        guard DebugRuntime.enabled else { return "disabled" }
        return logURL.path
    }

    private func appendLine(_ data: Data) {
        let url = logURL
        Task.detached {
        let newline = Data([0x0A])

        if FileManager.default.fileExists(atPath: url.path) {
            guard let handle = try? FileHandle(forWritingTo: url) else { return }
            defer { try? handle.close() }
            do {
                try handle.seekToEnd()
                try handle.write(contentsOf: data)
                try handle.write(contentsOf: newline)
            } catch {
                return
            }
        } else {
            var buffer = Data()
            buffer.append(data)
            buffer.append(newline)
            try? buffer.write(to: url, options: .atomic)
        }
        } // Task.detached
    }
}
