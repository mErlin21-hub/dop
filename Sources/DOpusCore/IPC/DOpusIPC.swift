import Foundation
#if os(macOS)
import Darwin
#endif

package struct IPCRequest: Codable, Sendable {
    package let id: String
    package let action: String
    package let params: [String: String]
    package let paths: [String]?

    package init(
        id: String = UUID().uuidString,
        action: String,
        params: [String: String] = [:],
        paths: [String]? = nil
    ) {
        self.id = id
        self.action = action
        self.params = params
        self.paths = paths
    }
}

package struct IPCResponse: Codable, Sendable {
    package let id: String
    package let ok: Bool
    package let message: String?
    package let data: [String: String]?
    package let items: [[String: String]]?

    package init(
        id: String,
        ok: Bool,
        message: String? = nil,
        data: [String: String]? = nil,
        items: [[String: String]]? = nil
    ) {
        self.id = id
        self.ok = ok
        self.message = message
        self.data = data
        self.items = items
    }
}

package enum DOpusIPCError: LocalizedError, Sendable {
    case unsupportedPlatform
    case pathTooLong(String)
    case socketFailed(String)
    case connectionFailed(String)
    case invalidResponse

    package var errorDescription: String? {
        switch self {
        case .unsupportedPlatform:
            return "DOpus Unix IPC is only supported on macOS."
        case .pathTooLong(let p):
            return "Socket path exceeds Unix domain socket limit: \(p)"
        case .socketFailed(let msg):
            return "IPC socket failed: \(msg)"
        case .connectionFailed(let msg):
            return "Could not connect to running DOpus app: \(msg)"
        case .invalidResponse:
            return "Received invalid response from DOpus."
        }
    }
}

/// User-private (`0600`) Unix domain socket server allowing `dopus-cli` and MCP agents
/// to inspect live pane context and trigger UI actions in the running DOpus app.
package actor DOpusIPCServer {
    package static let shared = DOpusIPCServer()

    package static var defaultSocketPath: String {
        if let override = ProcessInfo.processInfo.environment["DOPUS_IPC_SOCKET"], !override.isEmpty {
            return override
        }
        let cacheDir = FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Caches/DOpus", isDirectory: true)
        return cacheDir.appendingPathComponent("dopus.sock").path
    }

    private var listenFD: Int32 = -1
    private var acceptSource: (any DispatchSourceRead)?
    private var activeSocketPath: String?

    package init() {}

    package func start(
        socketPath: String = DOpusIPCServer.defaultSocketPath,
        handler: @Sendable @escaping (IPCRequest) async -> IPCResponse
    ) throws {
        #if !os(macOS)
        _ = socketPath
        _ = handler
        throw DOpusIPCError.unsupportedPlatform
        #else
        stop()

        let parent = URL(fileURLWithPath: socketPath).deletingLastPathComponent()
        try? FileManager.default.createDirectory(at: parent, withIntermediateDirectories: true)

        // Remove any stale socket file before binding.
        Darwin.unlink(socketPath)

        let fd = Darwin.socket(AF_UNIX, SOCK_STREAM, 0)
        guard fd >= 0 else {
            throw DOpusIPCError.socketFailed(String(cString: strerror(errno)))
        }

        let currentFlags = Darwin.fcntl(fd, F_GETFL, 0)
        if currentFlags >= 0 {
            _ = Darwin.fcntl(fd, F_SETFL, currentFlags | O_NONBLOCK)
        }

        var addr = sockaddr_un()
        addr.sun_family = sa_family_t(AF_UNIX)
        let utf8 = Array(socketPath.utf8)
        let maxLen = MemoryLayout.size(ofValue: addr.sun_path)
        guard utf8.count < maxLen else {
            Darwin.close(fd)
            throw DOpusIPCError.pathTooLong(socketPath)
        }
        withUnsafeMutableBytes(of: &addr.sun_path) { raw in
            for (i, byte) in utf8.enumerated() {
                raw[i] = byte
            }
            raw[utf8.count] = 0
        }

        let oldUmask = Darwin.umask(0o177)
        let bindResult = withUnsafePointer(to: &addr) { ptr in
            ptr.withMemoryRebound(to: sockaddr.self, capacity: 1) { sa in
                Darwin.bind(fd, sa, socklen_t(MemoryLayout<sockaddr_un>.size))
            }
        }
        Darwin.umask(oldUmask)
        guard bindResult == 0 else {
            let err = String(cString: strerror(errno))
            Darwin.close(fd)
            throw DOpusIPCError.socketFailed("bind failed: \(err)")
        }

        // Restrict socket to current user only (0600).
        Darwin.chmod(socketPath, 0o600)

        guard Darwin.listen(fd, 16) == 0 else {
            let err = String(cString: strerror(errno))
            Darwin.close(fd)
            Darwin.unlink(socketPath)
            throw DOpusIPCError.socketFailed("listen failed: \(err)")
        }

        let source = DispatchSource.makeReadSource(
            fileDescriptor: fd,
            queue: DispatchQueue.global(qos: .utility)
        )
        source.setEventHandler {
            Self.acceptPendingClients(listenFD: fd, handler: handler)
        }
        source.setCancelHandler {
            Darwin.close(fd)
        }
        source.resume()

        self.listenFD = fd
        self.acceptSource = source
        self.activeSocketPath = socketPath
        #endif
    }

    package func stop() {
        #if os(macOS)
        if let source = acceptSource {
            source.cancel()
            acceptSource = nil
            listenFD = -1
        } else if listenFD >= 0 {
            Darwin.close(listenFD)
            listenFD = -1
        }
        if let path = activeSocketPath {
            Darwin.unlink(path)
            activeSocketPath = nil
        }
        #endif
    }

    #if os(macOS)
    private static func acceptPendingClients(
        listenFD: Int32,
        handler: @Sendable @escaping (IPCRequest) async -> IPCResponse
    ) {
        while true {
            var clientAddr = sockaddr_storage()
            var clientLen = socklen_t(MemoryLayout<sockaddr_storage>.size)
            let clientFD = withUnsafeMutablePointer(to: &clientAddr) { ptr in
                ptr.withMemoryRebound(to: sockaddr.self, capacity: 1) { sa in
                    Darwin.accept(listenFD, sa, &clientLen)
                }
            }
            if clientFD < 0 {
                if errno == EINTR { continue }
                break
            }

            // Reject connections from any other UID.
            var peerUID: uid_t = 0
            var peerGID: gid_t = 0
            if Darwin.getpeereid(clientFD, &peerUID, &peerGID) == 0 && peerUID != Darwin.geteuid() {
                Darwin.close(clientFD)
                continue
            }

            // On macOS/BSD accepted sockets inherit O_NONBLOCK from the listen socket;
            // clear it so SO_RCVTIMEO/SO_SNDTIMEO govern reads and writes reliably.
            let clientFlags = Darwin.fcntl(clientFD, F_GETFL, 0)
            if clientFlags >= 0 && (clientFlags & O_NONBLOCK) != 0 {
                _ = Darwin.fcntl(clientFD, F_SETFL, clientFlags & ~O_NONBLOCK)
            }

            var noSigPipe: Int32 = 1
            Darwin.setsockopt(clientFD, SOL_SOCKET, SO_NOSIGPIPE, &noSigPipe, socklen_t(MemoryLayout<Int32>.size))

            var tv = timeval(tv_sec: 5, tv_usec: 0)
            Darwin.setsockopt(clientFD, SOL_SOCKET, SO_RCVTIMEO, &tv, socklen_t(MemoryLayout<timeval>.size))
            Darwin.setsockopt(clientFD, SOL_SOCKET, SO_SNDTIMEO, &tv, socklen_t(MemoryLayout<timeval>.size))

            DispatchQueue.global(qos: .userInitiated).async {
                guard let lineData = readLine(from: clientFD) else {
                    Darwin.close(clientFD)
                    return
                }
                guard let request = try? JSONDecoder().decode(IPCRequest.self, from: lineData) else {
                    let errResp = IPCResponse(id: "unknown", ok: false, message: "Invalid JSON request")
                    writeLine(errResp, to: clientFD)
                    Darwin.close(clientFD)
                    return
                }
                Task {
                    let response = await handler(request)
                    writeLine(response, to: clientFD)
                    Darwin.close(clientFD)
                }
            }
        }
    }

    fileprivate static func readLine(from fd: Int32, maxBytes: Int = 1_048_576) -> Data? {
        var data = Data()
        var buffer = [UInt8](repeating: 0, count: 4096)
        while data.count < maxBytes {
            let n = Darwin.read(fd, &buffer, buffer.count)
            if n == 0 { break }
            if n < 0 {
                if errno == EINTR { continue }
                return nil
            }
            if let nlIndex = buffer[0..<n].firstIndex(of: 0x0A) {
                data.append(contentsOf: buffer[0..<nlIndex])
                break
            }
            data.append(contentsOf: buffer[0..<n])
        }
        return data.isEmpty ? nil : data
    }

    fileprivate static func writeLine<T: Encodable>(_ value: T, to fd: Int32) {
        guard var encoded = try? JSONEncoder().encode(value) else { return }
        encoded.append(0x0A)
        encoded.withUnsafeBytes { raw in
            guard let base = raw.baseAddress else { return }
            var total = 0
            while total < encoded.count {
                let written = Darwin.write(fd, base.advanced(by: total), encoded.count - total)
                if written < 0 {
                    if errno == EINTR { continue }
                    break
                }
                total += written
            }
        }
    }
    #endif
}

package enum DOpusIPCClient {
    package static func send(
        _ request: IPCRequest,
        socketPath: String = DOpusIPCServer.defaultSocketPath,
        timeoutSeconds: Double = 3.0
    ) throws -> IPCResponse {
        #if !os(macOS)
        _ = request
        _ = socketPath
        _ = timeoutSeconds
        throw DOpusIPCError.unsupportedPlatform
        #else
        let fd = Darwin.socket(AF_UNIX, SOCK_STREAM, 0)
        guard fd >= 0 else {
            throw DOpusIPCError.socketFailed(String(cString: strerror(errno)))
        }
        defer { Darwin.close(fd) }

        var noSigPipe: Int32 = 1
        Darwin.setsockopt(fd, SOL_SOCKET, SO_NOSIGPIPE, &noSigPipe, socklen_t(MemoryLayout<Int32>.size))

        var tv = timeval(tv_sec: Int(timeoutSeconds), tv_usec: Int32((timeoutSeconds.truncatingRemainder(dividingBy: 1)) * 1_000_000))
        Darwin.setsockopt(fd, SOL_SOCKET, SO_RCVTIMEO, &tv, socklen_t(MemoryLayout<timeval>.size))
        Darwin.setsockopt(fd, SOL_SOCKET, SO_SNDTIMEO, &tv, socklen_t(MemoryLayout<timeval>.size))

        var addr = sockaddr_un()
        addr.sun_family = sa_family_t(AF_UNIX)
        let utf8 = Array(socketPath.utf8)
        guard utf8.count < MemoryLayout.size(ofValue: addr.sun_path) else {
            throw DOpusIPCError.pathTooLong(socketPath)
        }
        withUnsafeMutableBytes(of: &addr.sun_path) { raw in
            for (i, byte) in utf8.enumerated() {
                raw[i] = byte
            }
            raw[utf8.count] = 0
        }

        let connResult = withUnsafePointer(to: &addr) { ptr in
            ptr.withMemoryRebound(to: sockaddr.self, capacity: 1) { sa in
                Darwin.connect(fd, sa, socklen_t(MemoryLayout<sockaddr_un>.size))
            }
        }
        guard connResult == 0 else {
            throw DOpusIPCError.connectionFailed(String(cString: strerror(errno)))
        }

        DOpusIPCServer.writeLine(request, to: fd)

        guard let responseData = DOpusIPCServer.readLine(from: fd),
              let response = try? JSONDecoder().decode(IPCResponse.self, from: responseData) else {
            throw DOpusIPCError.invalidResponse
        }
        return response
        #endif
    }
}
