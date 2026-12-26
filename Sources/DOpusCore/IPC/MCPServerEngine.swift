import Foundation

/// Stdio JSON-RPC 2.0 Model Context Protocol (MCP) engine exposing DOpus's
/// dual-pane context, macOS-native search/inspect/compare/archive/rename-preview,
/// and human-in-the-loop transfer tools to AI agents.
package actor MCPServerEngine {
    package static let protocolVersion = "2024-11-05"
    package static let serverVersion = "0.9.5.1"

    private let socketPath: String
    private let fileSystem = FileSystemActor()
    private let searchActor = SearchActor()
    private let archiveActor = ArchiveActor()

    package init(socketPath: String = DOpusIPCServer.defaultSocketPath) {
        self.socketPath = socketPath
    }

    /// Handle a single JSON-RPC 2.0 message line.
    /// Returns `nil` for notifications (no response expected).
    package func handleMessage(_ jsonLine: String) async -> String? {
        guard let data = jsonLine.data(using: .utf8),
              let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return Self.encodeError(id: NSNull(), code: -32700, message: "Parse error")
        }

        let id = object["id"]
        guard let method = object["method"] as? String else {
            if let id {
                return Self.encodeError(id: id, code: -32600, message: "Invalid Request")
            }
            return nil
        }

        let params = (object["params"] as? [String: Any]) ?? [:]

        // Notifications have no id and receive no reply.
        if id == nil {
            return nil
        }
        let responseID = id!

        switch method {
        case "initialize":
            let result: [String: Any] = [
                "protocolVersion": Self.protocolVersion,
                "capabilities": [
                    "tools": [:] as [String: Any]
                ],
                "serverInfo": [
                    "name": "dopus",
                    "version": Self.serverVersion
                ]
            ]
            return Self.encodeResult(id: responseID, result: result)

        case "ping":
            return Self.encodeResult(id: responseID, result: [:] as [String: Any])

        case "tools/list":
            return Self.encodeResult(id: responseID, result: ["tools": Self.toolDefinitions()])

        case "tools/call":
            guard let name = params["name"] as? String else {
                return Self.encodeError(id: responseID, code: -32602, message: "Missing tool name")
            }
            let args = (params["arguments"] as? [String: Any]) ?? [:]
            let (text, isError) = await callTool(name: name, arguments: args)
            let result: [String: Any] = [
                "content": [
                    ["type": "text", "text": text]
                ],
                "isError": isError
            ]
            return Self.encodeResult(id: responseID, result: result)

        default:
            return Self.encodeError(id: responseID, code: -32601, message: "Method not found: \(method)")
        }
    }

    // MARK: - Tool definitions

    package static func toolDefinitions() -> [[String: Any]] {
        [
            [
                "name": "dopus_get_context",
                "description": "Read the live state of the running DOpus dual-pane file manager (left/right paths, active pane, selected files, open tabs, running ops, mounted network shares).",
                "inputSchema": [
                    "type": "object",
                    "properties": [:] as [String: Any]
                ]
            ],
            [
                "name": "dopus_navigate",
                "description": "Navigate a pane in the running DOpus window to a folder path and optionally select a file.",
                "inputSchema": [
                    "type": "object",
                    "properties": [
                        "pane": ["type": "string", "enum": ["left", "right", "active"], "description": "Target pane"],
                        "path": ["type": "string", "description": "Absolute or ~-relative folder path"],
                        "select": ["type": "string", "description": "Optional filename to highlight"]
                    ],
                    "required": ["path"]
                ]
            ],
            [
                "name": "dopus_compare",
                "description": "Compare two directories by name, size, modification date, and optional SHA-256 content hash. Can also open the Compare & Sync sheet in DOpus.",
                "inputSchema": [
                    "type": "object",
                    "properties": [
                        "left": ["type": "string", "description": "Left directory path"],
                        "right": ["type": "string", "description": "Right directory path"],
                        "include_hidden": ["type": "boolean"],
                        "checksum": ["type": "boolean", "description": "Verify same-size files with SHA-256"],
                        "show_in_ui": ["type": "boolean", "description": "Open Compare & Sync UI in DOpus"]
                    ],
                    "required": ["left", "right"]
                ]
            ],
            [
                "name": "dopus_search",
                "description": "Search files via macOS Spotlight (fast indexed filename search) or recursive content search.",
                "inputSchema": [
                    "type": "object",
                    "properties": [
                        "query": ["type": "string", "description": "Search text or filename fragment"],
                        "scope": ["type": "string", "description": "Directory to search in (defaults to ~)"],
                        "mode": ["type": "string", "enum": ["spotlight", "content"], "description": "Search mode"],
                        "limit": ["type": "integer", "description": "Max results (default 100)"]
                    ],
                    "required": ["query"]
                ]
            ],
            [
                "name": "dopus_inspect",
                "description": "Inspect file or folder metadata including recursive folder size, POSIX permissions, Finder tags, xattrs, and optional CryptoKit SHA-256/MD5 checksums.",
                "inputSchema": [
                    "type": "object",
                    "properties": [
                        "path": ["type": "string", "description": "File or folder path"],
                        "hashes": ["type": "boolean", "description": "Compute SHA-256 and MD5 for regular files"],
                        "show_in_ui": ["type": "boolean", "description": "Open Get Info sheet in DOpus"]
                    ],
                    "required": ["path"]
                ]
            ],
            [
                "name": "dopus_archive",
                "description": "List, extract (Zip Slip protected), or create .zip/.tar/.7z archives via ArchiveActor.",
                "inputSchema": [
                    "type": "object",
                    "properties": [
                        "operation": ["type": "string", "enum": ["list", "extract", "create"]],
                        "archive_path": ["type": "string", "description": "Path to archive file"],
                        "destination": ["type": "string", "description": "Extraction folder (for extract)"],
                        "sources": ["type": "array", "items": ["type": "string"], "description": "Source paths (for create)"]
                    ],
                    "required": ["operation", "archive_path"]
                ]
            ],
            [
                "name": "dopus_batch_rename_preview",
                "description": "Dry-run preview of batch rename rules with conflict detection. Optionally opens Batch Rename UI in DOpus for human confirmation (never renames silently).",
                "inputSchema": [
                    "type": "object",
                    "properties": [
                        "paths": ["type": "array", "items": ["type": "string"], "description": "File paths to rename"],
                        "pattern": ["type": "string", "description": "Pattern using [N], [E], [C], [P] (default [N])"],
                        "find": ["type": "string"],
                        "replace": ["type": "string"],
                        "regex": ["type": "boolean"],
                        "prefix": ["type": "string"],
                        "suffix": ["type": "string"],
                        "case": ["type": "string", "enum": ["unchanged", "lowercase", "uppercase", "titleCase"]],
                        "open_in_ui": ["type": "boolean", "description": "Open Batch Rename sheet in DOpus for review"]
                    ],
                    "required": ["paths"]
                ]
            ],
            [
                "name": "dopus_transfer",
                "description": "Copy or move files safely with conflict policy (rename/skip/overwrite). Uses running DOpus OperationsQueue when available so the user can monitor and cancel with Esc.",
                "inputSchema": [
                    "type": "object",
                    "properties": [
                        "mode": ["type": "string", "enum": ["copy", "move"]],
                        "sources": ["type": "array", "items": ["type": "string"]],
                        "destination": ["type": "string"],
                        "policy": ["type": "string", "enum": ["rename", "skip", "overwrite"], "description": "Default: rename"]
                    ],
                    "required": ["mode", "sources", "destination"]
                ]
            ],
            [
                "name": "dopus_quicklook",
                "description": "Toggle the native Quick Look preview panel in the running DOpus window for the given file paths.",
                "inputSchema": [
                    "type": "object",
                    "properties": [
                        "paths": ["type": "array", "items": ["type": "string"]]
                    ],
                    "required": ["paths"]
                ]
            ]
        ]
    }

    // MARK: - Tool execution

    private func sendIPC(_ request: IPCRequest) async throws -> IPCResponse {
        let sock = self.socketPath
        return try await Task.detached(priority: .userInitiated) {
            try DOpusIPCClient.send(request, socketPath: sock)
        }.value
    }

    private func callTool(name: String, arguments: [String: Any]) async -> (String, Bool) {
        do {
            switch name {
            case "dopus_get_context":
                let resp = try await sendIPC(IPCRequest(action: "getContext"))
                return (Self.jsonString(resp), !resp.ok)

            case "dopus_navigate":
                guard let rawPath = arguments["path"] as? String else {
                    return ("Missing required 'path' argument.", true)
                }
                var params: [String: String] = [
                    "path": Self.expand(rawPath),
                    "pane": (arguments["pane"] as? String) ?? "active"
                ]
                if let select = arguments["select"] as? String {
                    params["select"] = select
                }
                let resp = try await sendIPC(IPCRequest(action: "navigate", params: params))
                return (Self.jsonString(resp), !resp.ok)

            case "dopus_compare":
                guard let leftRaw = arguments["left"] as? String,
                      let rightRaw = arguments["right"] as? String else {
                    return ("Missing required 'left' or 'right' argument.", true)
                }
                let left = URL(fileURLWithPath: Self.expand(leftRaw))
                let right = URL(fileURLWithPath: Self.expand(rightRaw))
                let includeHidden = (arguments["include_hidden"] as? Bool) ?? false
                let checksum = (arguments["checksum"] as? Bool) ?? false
                if (arguments["show_in_ui"] as? Bool) == true {
                    _ = try? await sendIPC(
                        IPCRequest(action: "openCompare", params: ["left": left.path, "right": right.path])
                    )
                }
                let entries = try await DirectoryCompareEngine.compare(
                    leftDir: left,
                    rightDir: right,
                    includeHidden: includeHidden,
                    verifyChecksum: checksum
                )
                let payload = entries.map { e -> [String: Any] in
                    [
                        "name": e.name,
                        "isDirectory": e.isDirectory,
                        "status": e.status.rawValue,
                        "leftSize": e.leftEntry?.size as Any,
                        "rightSize": e.rightEntry?.size as Any
                    ]
                }
                return (Self.jsonStringAny(payload), false)

            case "dopus_search":
                guard let query = arguments["query"] as? String, !query.isEmpty else {
                    return ("Missing required 'query' argument.", true)
                }
                let scope = URL(fileURLWithPath: Self.expand((arguments["scope"] as? String) ?? "~"))
                let mode = (arguments["mode"] as? String) ?? "spotlight"
                guard mode == "spotlight" || mode == "content" else {
                    return ("Invalid search mode '\(mode)'. Expected 'spotlight' or 'content'.", true)
                }
                let limit = min(500, max(1, (arguments["limit"] as? Int) ?? 100))

                var results: [[String: Any]] = []
                if mode == "content" {
                    let pattern = NSRegularExpression.escapedPattern(for: query)
                    for try await match in searchActor.searchContent(pattern: pattern, in: scope, options: SearchOptions()) {
                        results.append([
                            "path": match.file.url.path,
                            "line": match.lineNumber,
                            "text": match.lineText
                        ])
                        if results.count >= limit { break }
                    }
                } else {
                    for try await entry in searchActor.searchSpotlight(query: query, in: scope) {
                        results.append([
                            "path": entry.url.path,
                            "isDirectory": entry.isDirectory,
                            "size": entry.size
                        ])
                        if results.count >= limit { break }
                    }
                }
                return (Self.jsonStringAny(results), false)

            case "dopus_inspect":
                guard let rawPath = arguments["path"] as? String else {
                    return ("Missing required 'path' argument.", true)
                }
                let url = URL(fileURLWithPath: Self.expand(rawPath))
                if (arguments["show_in_ui"] as? Bool) == true {
                    _ = try? await sendIPC(
                        IPCRequest(action: "openInspector", params: ["path": url.path])
                    )
                }
                let info = try await FileInspectorService.inspect(url, calculateFolderSize: true)
                var payload: [String: Any] = [
                    "path": info.url.path,
                    "name": info.name,
                    "isDirectory": info.isDirectory,
                    "isSymlink": info.isSymlink,
                    "size": info.size,
                    "contentType": info.contentTypeIdentifier,
                    "permissionsOctal": info.octalPermissions,
                    "permissionsSymbolic": info.symbolicPermissions,
                    "tags": info.tags,
                    "extendedAttributes": info.extendedAttributes
                ]
                if let count = info.itemCount { payload["itemCount"] = count }
                if let target = info.symlinkTarget { payload["symlinkTarget"] = target }
                if (arguments["hashes"] as? Bool) == true && !info.isDirectory {
                    let hashes = try await FileInspectorService.computeHashes(for: url)
                    payload["sha256"] = hashes.sha256
                    payload["md5"] = hashes.md5
                }
                return (Self.jsonStringAny(payload), false)

            case "dopus_archive":
                guard let op = arguments["operation"] as? String,
                      let rawArchive = arguments["archive_path"] as? String else {
                    return ("Missing required 'operation' or 'archive_path'.", true)
                }
                let archiveURL = URL(fileURLWithPath: Self.expand(rawArchive))
                switch op {
                case "list":
                    let entries = try await archiveActor.list(archiveURL)
                    let payload = entries.map { e -> [String: Any] in
                        [
                            "path": e.id,
                            "name": e.name,
                            "isDirectory": e.isDirectory,
                            "size": e.size,
                            "compressedSize": e.compressedSize
                        ]
                    }
                    return (Self.jsonStringAny(payload), false)
                case "extract":
                    guard let destRaw = arguments["destination"] as? String else {
                        return ("Missing required 'destination' for extract.", true)
                    }
                    let dest = URL(fileURLWithPath: Self.expand(destRaw))
                    try await archiveActor.extract([], from: archiveURL, to: dest)
                    return (Self.jsonStringAny(["ok": true, "destination": dest.path]), false)
                case "create":
                    guard let sourcesRaw = arguments["sources"] as? [String], !sourcesRaw.isEmpty else {
                        return ("Missing required 'sources' for create.", true)
                    }
                    let detected = ArchiveActor.detectFormat(for: archiveURL)
                    guard detected == nil || detected == .zip else {
                        return ("Archive creation currently supports .zip only (got '\(detected!.rawValue)').", true)
                    }
                    let sources = sourcesRaw.map { URL(fileURLWithPath: Self.expand($0)) }
                    try await archiveActor.create(at: archiveURL, format: .zip, from: sources)
                    return (Self.jsonStringAny(["ok": true, "archive": archiveURL.path]), false)
                default:
                    return ("Unsupported archive operation: \(op)", true)
                }

            case "dopus_batch_rename_preview":
                guard let rawPaths = arguments["paths"] as? [String], !rawPaths.isEmpty else {
                    return ("Missing required 'paths' array.", true)
                }
                let urls = rawPaths.map { URL(fileURLWithPath: Self.expand($0)) }
                let caseTransform: RenameCaseTransform = {
                    switch arguments["case"] as? String {
                    case "lowercase": return .lowercase
                    case "uppercase": return .uppercase
                    case "titleCase": return .titleCase
                    default:          return .unchanged
                    }
                }()
                let rule = BatchRenameRule(
                    pattern: (arguments["pattern"] as? String) ?? "[N]",
                    findText: (arguments["find"] as? String) ?? "",
                    replaceText: (arguments["replace"] as? String) ?? "",
                    useRegex: (arguments["regex"] as? Bool) ?? false,
                    prefix: (arguments["prefix"] as? String) ?? "",
                    suffix: (arguments["suffix"] as? String) ?? "",
                    caseTransform: caseTransform
                )
                if (arguments["open_in_ui"] as? Bool) == true {
                    _ = try? await sendIPC(
                        IPCRequest(action: "openBatchRename", paths: urls.map(\.path))
                    )
                }
                let items = BatchRenameEngine.preview(urls: urls, rule: rule)
                let payload = items.map { item -> [String: Any] in
                    [
                        "original": item.originalName,
                        "proposed": item.proposedName,
                        "changed": item.changed,
                        "conflict": item.conflict as Any
                    ]
                }
                return (Self.jsonStringAny(payload), false)

            case "dopus_transfer":
                guard let modeRaw = arguments["mode"] as? String,
                      let sourcesRaw = arguments["sources"] as? [String],
                      !sourcesRaw.isEmpty,
                      let destRaw = arguments["destination"] as? String else {
                    return ("Missing required 'mode', non-empty 'sources', or 'destination'.", true)
                }
                guard modeRaw == "copy" || modeRaw == "move" else {
                    return ("Invalid transfer mode '\(modeRaw)'. Expected 'copy' or 'move'.", true)
                }
                let sources = sourcesRaw.map { Self.expand($0) }
                let dest = Self.expand(destRaw)
                let policyRaw = (arguments["policy"] as? String) ?? "rename"

                do {
                    let resp = try await sendIPC(
                        IPCRequest(
                            action: "queueTransfer",
                            params: ["mode": modeRaw, "destination": dest, "policy": policyRaw],
                            paths: sources
                        )
                    )
                    return (Self.jsonString(resp), !resp.ok)
                } catch DOpusIPCError.connectionFailed {
                    // Fallback only when the GUI app is not running.
                }

                let mode: TransferMode = modeRaw == "move" ? .move : .copy
                let policy: ConflictPolicy = ConflictPolicy(rawValue: policyRaw) ?? .rename
                let srcURLs = sources.map { URL(fileURLWithPath: $0) }
                let dstURL = URL(fileURLWithPath: dest)
                let stream = mode == .move
                    ? await fileSystem.moveItems(srcURLs, to: dstURL, policy: policy)
                    : await fileSystem.copyItems(srcURLs, to: dstURL, policy: policy)
                for try await _ in stream {}
                return (Self.jsonStringAny(["ok": true, "mode": modeRaw, "count": srcURLs.count, "destination": dest]), false)

            case "dopus_quicklook":
                guard let rawPaths = arguments["paths"] as? [String], !rawPaths.isEmpty else {
                    return ("Missing required 'paths' array.", true)
                }
                let resp = try await sendIPC(
                    IPCRequest(action: "quickLook", paths: rawPaths.map { Self.expand($0) })
                )
                return (Self.jsonString(resp), !resp.ok)

            default:
                return ("Unknown tool: \(name)", true)
            }
        } catch {
            return ("Error: \(error.localizedDescription)", true)
        }
    }

    private static func expand(_ path: String) -> String {
        (path as NSString).expandingTildeInPath
    }

    private static func jsonString<T: Encodable>(_ value: T) -> String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        guard let data = try? encoder.encode(value), let str = String(data: data, encoding: .utf8) else {
            return "{}"
        }
        return str
    }

    private static func jsonStringAny(_ value: Any) -> String {
        guard JSONSerialization.isValidJSONObject(value),
              let data = try? JSONSerialization.data(withJSONObject: value, options: [.prettyPrinted, .sortedKeys]),
              let str = String(data: data, encoding: .utf8) else {
            return "[]"
        }
        return str
    }

    private static func encodeResult(id: Any, result: [String: Any]) -> String {
        let payload: [String: Any] = ["jsonrpc": "2.0", "id": id, "result": result]
        guard let data = try? JSONSerialization.data(withJSONObject: payload),
              let str = String(data: data, encoding: .utf8) else {
            return "{\"jsonrpc\":\"2.0\",\"id\":null,\"error\":{\"code\":-32603,\"message\":\"Internal encoding error\"}}"
        }
        return str
    }

    private static func encodeError(id: Any, code: Int, message: String) -> String {
        let payload: [String: Any] = [
            "jsonrpc": "2.0",
            "id": id,
            "error": ["code": code, "message": message]
        ]
        guard let data = try? JSONSerialization.data(withJSONObject: payload),
              let str = String(data: data, encoding: .utf8) else {
            return "{\"jsonrpc\":\"2.0\",\"id\":null,\"error\":{\"code\":-32603,\"message\":\"Internal error\"}}"
        }
        return str
    }
}
