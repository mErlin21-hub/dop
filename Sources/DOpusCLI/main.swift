import DOpusCore
import Foundation

@main
struct DOpusCLI {
    static func main() async {
        let args = Array(CommandLine.arguments.dropFirst())
        guard let command = args.first else {
            printUsage()
            return
        }

        switch command {
        case "--help", "-h", "help":
            printUsage()

        case "--version", "-v", "version":
            print("dopus-cli \(MCPServerEngine.serverVersion)")

        case "mcp":
            await runMCPServer()

        case "context":
            do {
                let resp = try DOpusIPCClient.send(IPCRequest(action: "getContext"))
                printJSON(resp)
            } catch {
                fputs("Error: \(error.localizedDescription)\n", stderr)
                exit(1)
            }

        case "open":
            let rest = Array(args.dropFirst())
            let positional = positionalWithoutFlagValues(rest, flagsWithValues: ["--select"])
            guard let left = positional.first else {
                fputs("Usage: dopus open <left-path> [right-path] [--select <name>]\n", stderr)
                exit(2)
            }
            let selectName = flagValue("--select", in: rest)
            do {
                var params = ["pane": "left", "path": expand(left)]
                if let selectName { params["select"] = selectName }
                let leftResp = try DOpusIPCClient.send(IPCRequest(action: "navigate", params: params))
                guard leftResp.ok else {
                    fputs("Error: \(leftResp.message ?? "navigate left failed")\n", stderr)
                    exit(1)
                }
                if positional.count >= 2 {
                    let right = positional[1]
                    let rightResp = try DOpusIPCClient.send(IPCRequest(action: "navigate", params: ["pane": "right", "path": expand(right)]))
                    guard rightResp.ok else {
                        fputs("Error: \(rightResp.message ?? "navigate right failed")\n", stderr)
                        exit(1)
                    }
                }
            } catch {
                fputs("Error: \(error.localizedDescription)\n", stderr)
                exit(1)
            }

        case "quicklook":
            let paths = args.dropFirst().filter { !$0.hasPrefix("--") }.map(expand)
            guard !paths.isEmpty else {
                fputs("Usage: dopus quicklook <path...>\n", stderr)
                exit(2)
            }
            do {
                let resp = try DOpusIPCClient.send(IPCRequest(action: "quickLook", paths: paths))
                guard resp.ok else {
                    fputs("Error: \(resp.message ?? "quicklook failed")\n", stderr)
                    exit(1)
                }
            } catch {
                fputs("Error: \(error.localizedDescription)\n", stderr)
                exit(1)
            }

        case "inspect":
            let rest = Array(args.dropFirst())
            guard let rawPath = rest.first(where: { !$0.hasPrefix("--") }) else {
                fputs("Usage: dopus inspect <path> [--hash] [--ui]\n", stderr)
                exit(2)
            }
            let url = URL(fileURLWithPath: expand(rawPath))
            if rest.contains("--ui") {
                _ = try? DOpusIPCClient.send(IPCRequest(action: "openInspector", params: ["path": url.path]))
            }
            do {
                let info = try await FileInspectorService.inspect(url, calculateFolderSize: true)
                var dict: [String: Any] = [
                    "path": info.url.path,
                    "name": info.name,
                    "isDirectory": info.isDirectory,
                    "size": info.size,
                    "permissionsOctal": info.octalPermissions,
                    "permissionsSymbolic": info.symbolicPermissions,
                    "tags": info.tags,
                    "extendedAttributes": info.extendedAttributes
                ]
                if let count = info.itemCount { dict["itemCount"] = count }
                if rest.contains("--hash") && !info.isDirectory {
                    let hashes = try await FileInspectorService.computeHashes(for: url)
                    dict["sha256"] = hashes.sha256
                    dict["md5"] = hashes.md5
                }
                printJSONObject(dict)
            } catch {
                fputs("Error: \(error.localizedDescription)\n", stderr)
                exit(1)
            }

        case "compare":
            let rest = Array(args.dropFirst())
            let positional = rest.filter { !$0.hasPrefix("--") }
            guard positional.count >= 2 else {
                fputs("Usage: dopus compare <left> <right> [--checksum] [--ui]\n", stderr)
                exit(2)
            }
            let left = URL(fileURLWithPath: expand(positional[0]))
            let right = URL(fileURLWithPath: expand(positional[1]))
            if rest.contains("--ui") {
                _ = try? DOpusIPCClient.send(IPCRequest(action: "openCompare", params: ["left": left.path, "right": right.path]))
            }
            do {
                let entries = try await DirectoryCompareEngine.compare(
                    leftDir: left,
                    rightDir: right,
                    verifyChecksum: rest.contains("--checksum")
                )
                let arr = entries.map { ["name": $0.name, "status": $0.status.rawValue, "isDirectory": $0.isDirectory] as [String: Any] }
                printJSONObject(arr)
            } catch {
                fputs("Error: \(error.localizedDescription)\n", stderr)
                exit(1)
            }

        case "search":
            let rest = Array(args.dropFirst())
            let positional = positionalWithoutFlagValues(rest, flagsWithValues: ["--in", "--mode", "--limit"])
            guard let query = positional.first, !query.isEmpty else {
                fputs("Usage: dopus search <query> [--in <dir>] [--mode spotlight|content] [--limit <n>]\n", stderr)
                exit(2)
            }
            let scope = URL(fileURLWithPath: expand(flagValue("--in", in: rest) ?? "~"))
            let mode = flagValue("--mode", in: rest) ?? "spotlight"
            guard mode == "spotlight" || mode == "content" else {
                fputs("Invalid search mode '\(mode)'. Expected 'spotlight' or 'content'.\n", stderr)
                exit(2)
            }
            let limit = max(1, Int(flagValue("--limit", in: rest) ?? "100") ?? 100)
            let actor = SearchActor()
            var out: [[String: Any]] = []
            do {
                if mode == "content" {
                    let pattern = NSRegularExpression.escapedPattern(for: query)
                    for try await m in actor.searchContent(pattern: pattern, in: scope) {
                        out.append(["path": m.file.url.path, "line": m.lineNumber, "text": m.lineText])
                        if out.count >= limit { break }
                    }
                } else {
                    for try await e in actor.searchSpotlight(query: query, in: scope) {
                        out.append(["path": e.url.path, "isDirectory": e.isDirectory, "size": e.size])
                        if out.count >= limit { break }
                    }
                }
                printJSONObject(out)
            } catch {
                fputs("Error: \(error.localizedDescription)\n", stderr)
                exit(1)
            }

        case "archive":
            let rest = Array(args.dropFirst())
            guard rest.count >= 2 else {
                fputs("Usage: dopus archive list <archive> | extract <archive> <dest> | create <archive.zip> <sources...>\n", stderr)
                exit(2)
            }
            let sub = rest[0]
            let archiveURL = URL(fileURLWithPath: expand(rest[1]))
            let actor = ArchiveActor()
            do {
                switch sub {
                case "list":
                    let entries = try await actor.list(archiveURL)
                    printJSONObject(entries.map { ["path": $0.id, "size": $0.size, "isDirectory": $0.isDirectory] as [String: Any] })
                case "extract":
                    guard rest.count >= 3 else {
                        fputs("Missing destination path.\n", stderr)
                        exit(2)
                    }
                    try await actor.extract([], from: archiveURL, to: URL(fileURLWithPath: expand(rest[2])))
                    printJSONObject(["ok": true])
                case "create":
                    guard rest.count >= 3 else {
                        fputs("Missing source paths.\n", stderr)
                        exit(2)
                    }
                    let detected = ArchiveActor.detectFormat(for: archiveURL)
                    guard detected == nil || detected == .zip else {
                        fputs("Archive creation currently supports .zip only.\n", stderr)
                        exit(2)
                    }
                    let sources = rest.dropFirst(2).map { URL(fileURLWithPath: expand($0)) }
                    try await actor.create(at: archiveURL, format: .zip, from: sources)
                    printJSONObject(["ok": true])
                default:
                    fputs("Unknown archive subcommand: \(sub)\n", stderr)
                    exit(2)
                }
            } catch {
                fputs("Error: \(error.localizedDescription)\n", stderr)
                exit(1)
            }

        case "rename-preview":
            let rest = Array(args.dropFirst())
            let find = flagValue("--find", in: rest) ?? ""
            let replace = flagValue("--replace", in: rest) ?? ""
            let pattern = flagValue("--pattern", in: rest) ?? "[N]"
            let regex = rest.contains("--regex")
            let files = positionalWithoutFlagValues(rest, flagsWithValues: ["--find", "--replace", "--pattern"]).map { URL(fileURLWithPath: expand($0)) }
            guard !files.isEmpty else {
                fputs("Usage: dopus rename-preview <files...> [--pattern <p>] [--find <f> --replace <r>] [--regex] [--ui]\n", stderr)
                exit(2)
            }
            if rest.contains("--ui") {
                _ = try? DOpusIPCClient.send(IPCRequest(action: "openBatchRename", paths: files.map(\.path)))
            }
            let rule = BatchRenameRule(pattern: pattern, findText: find, replaceText: replace, useRegex: regex)
            let items = BatchRenameEngine.preview(urls: files, rule: rule)
            printJSONObject(items.map {
                [
                    "original": $0.originalName,
                    "proposed": $0.proposedName,
                    "changed": $0.changed,
                    "conflict": $0.conflict as Any
                ] as [String: Any]
            })

        default:
            fputs("Unknown command: \(command)\n", stderr)
            printUsage()
            exit(2)
        }
    }

    private static func runMCPServer() async {
        let engine = MCPServerEngine()
        while let line = readLine(strippingNewline: true) {
            let trimmed = line.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else { continue }
            if let response = await engine.handleMessage(trimmed) {
                print(response)
                fflush(stdout)
            }
        }
    }

    private static func expand(_ path: String) -> String {
        let expanded = (path as NSString).expandingTildeInPath
        return URL(fileURLWithPath: expanded).standardizedFileURL.path
    }

    private static func flagValue(_ flag: String, in args: [String]) -> String? {
        guard let idx = args.firstIndex(of: flag), idx + 1 < args.count else { return nil }
        return args[idx + 1]
    }

    private static func positionalWithoutFlagValues(_ args: [String], flagsWithValues: Set<String>) -> [String] {
        var result: [String] = []
        var i = 0
        while i < args.count {
            let arg = args[i]
            if flagsWithValues.contains(arg) {
                i += 2
                continue
            }
            if arg.hasPrefix("--") {
                i += 1
                continue
            }
            result.append(arg)
            i += 1
        }
        return result
    }

    private static func printJSON<T: Encodable>(_ value: T) {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        if let data = try? encoder.encode(value), let s = String(data: data, encoding: .utf8) {
            print(s)
        }
    }

    private static func printJSONObject(_ obj: Any) {
        if let data = try? JSONSerialization.data(withJSONObject: obj, options: [.prettyPrinted, .sortedKeys]),
           let s = String(data: data, encoding: .utf8) {
            print(s)
        }
    }

    private static func printUsage() {
        print("""
        DOpus CLI & MCP Server (\(MCPServerEngine.serverVersion))

        Usage:
          dopus open <left> [right] [--select <name>]
          dopus context
          dopus inspect <path> [--hash] [--ui]
          dopus compare <left> <right> [--checksum] [--ui]
          dopus search <query> [--in <dir>] [--mode spotlight|content] [--limit <n>]
          dopus archive list <archive> | extract <archive> <dest> | create <archive.zip> <sources...>
          dopus rename-preview <files...> [--pattern <p>] [--find <f> --replace <r>] [--regex] [--ui]
          dopus quicklook <path...>
          dopus mcp                     Run stdio MCP server for AI agents

        MCP client configuration example:
          {
            "mcpServers": {
              "dopus": {
                "command": "/Applications/DOpus.app/Contents/Helpers/dopus",
                "args": ["mcp"]
              }
            }
          }
        """)
    }
}
