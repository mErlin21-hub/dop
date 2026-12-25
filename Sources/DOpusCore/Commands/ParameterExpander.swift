import Foundation

/// Context provided to parameter expansion operations.
package struct ExpansionContext: Sendable {
    package let selectedEntries: [FileEntry]
    package let sourceDirectory: URL
    package let destinationDirectory: URL?
    package let variables: [String: String]
    package let promptResponses: [String: String]

    package init(
        selectedEntries: [FileEntry] = [],
        sourceDirectory: URL,
        destinationDirectory: URL? = nil,
        variables: [String: String] = [:],
        promptResponses: [String: String] = [:]
    ) {
        self.selectedEntries = selectedEntries
        self.sourceDirectory = sourceDirectory
        self.destinationDirectory = destinationDirectory
        self.variables = variables
        self.promptResponses = promptResponses
    }
}

/// Describes an interactive `{r}` / `{r:Prompt}` token discovered in a command template.
package struct PromptToken: Equatable, Sendable {
    package let raw: String
    package let prompt: String

    package init(raw: String, prompt: String) {
        self.raw = raw
        self.prompt = prompt
    }
}

/// Expands template strings containing parameter tokens like {f}, {F}, {s}, {d}, {e}, {b}, etc.
/// Uses a single-pass left-to-right scanner so expanded values are never re-expanded.
package struct ParameterExpander {

    /// Expand all tokens in a template string given a context.
    ///
    /// Supported tokens:
    /// - `{f}` — single selected filename (or empty if none selected)
    /// - `{F}` — all selected filenames space-separated and double-quoted (shell-escaped)
    /// - `{p}` — single selected full path (or empty if none selected)
    /// - `{P}` — all selected full paths space-separated and double-quoted (shell-escaped)
    /// - `{s}` — source directory path
    /// - `{d}` — destination directory path (or empty if not set)
    /// - `{n}` — last path component of source directory (volume/folder name)
    /// - `{e}` — file extension of first selected item (dot included)
    /// - `{b}` — basename without extension of first selected item
    /// - `{~}` — home directory path
    /// - `{v:name}` — user-defined variable
    /// - `{{` — escaped left brace (literal `{`)
    /// - `}}` — escaped right brace (literal `}`)
    package static func expand(
        template: String,
        context: ExpansionContext,
        shellEscape: Bool = false
    ) throws -> String {
        var output = ""
        output.reserveCapacity(template.count)
        var inDoubleQuotes = false
        var inSingleQuotes = false
        var escapedChar = false

        var i = template.startIndex
        while i < template.endIndex {
            let ch = template[i]
            let next = template.index(after: i)

            if ch == "{" {
                if next < template.endIndex && template[next] == "{" {
                    output.append("{")
                    escapedChar = false
                    i = template.index(after: next)
                    continue
                }
                if let closeIdx = template[next...].firstIndex(of: "}") {
                    let inside = String(template[next..<closeIdx])
                    let raw = String(template[i...closeIdx])
                    if let token = parseToken(raw: raw, inside: inside) {
                        let expanded = expandToken(token, context: context)
                        if shellEscape {
                            output.append(
                                escapeTokenForShell(
                                    tokenName: token.name,
                                    value: expanded,
                                    inDoubleQuotes: inDoubleQuotes,
                                    inSingleQuotes: inSingleQuotes
                                )
                            )
                        } else {
                            output.append(expanded)
                        }
                        escapedChar = false
                        i = template.index(after: closeIdx)
                        continue
                    }
                }
                output.append(ch)
                escapedChar = false
                i = next
            } else if ch == "}" {
                if next < template.endIndex && template[next] == "}" {
                    output.append("}")
                    escapedChar = false
                    i = template.index(after: next)
                    continue
                }
                output.append(ch)
                escapedChar = false
                i = next
            } else {
                if shellEscape {
                    if ch == "'" && !inDoubleQuotes {
                        inSingleQuotes.toggle()
                        escapedChar = false
                    } else if ch == "\"" && !inSingleQuotes && !escapedChar {
                        inDoubleQuotes.toggle()
                        escapedChar = false
                    } else if ch == "\\" && !inSingleQuotes && !escapedChar {
                        escapedChar = true
                    } else {
                        escapedChar = false
                    }
                }
                output.append(ch)
                i = next
            }
        }

        return output
    }

    private static func escapeTokenForShell(
        tokenName: String,
        value: String,
        inDoubleQuotes: Bool,
        inSingleQuotes: Bool
    ) -> String {
        // {F} and {P} are already formatted as space-separated double-quoted tokens.
        if tokenName == "F" || tokenName == "P" {
            return value
        }
        guard !value.isEmpty else { return "" }
        if inSingleQuotes {
            return value.replacingOccurrences(of: "'", with: "'\\''")
        }
        if inDoubleQuotes {
            return escapeForDoubleQuotes(value)
        }
        return shellSingleQuote(value)
    }

    /// Scan a template for unique `{r}` / `{r:Prompt}` tokens in order of first appearance.
    /// Respects `{{` / `}}` escaping so escaped braces are ignored.
    package static func promptTokens(in template: String) -> [PromptToken] {
        var found: [PromptToken] = []
        var seen = Set<String>()
        var i = template.startIndex
        while i < template.endIndex {
            let ch = template[i]
            let next = template.index(after: i)
            if ch == "{" {
                if next < template.endIndex && template[next] == "{" {
                    i = template.index(after: next)
                    continue
                }
                if let closeIdx = template[next...].firstIndex(of: "}") {
                    let inside = String(template[next..<closeIdx])
                    let raw = String(template[i...closeIdx])
                    if let token = parseToken(raw: raw, inside: inside), token.name == "r" {
                        if !seen.contains(raw) {
                            seen.insert(raw)
                            let label = token.argument.trimmingCharacters(in: .whitespacesAndNewlines)
                            found.append(PromptToken(raw: raw, prompt: label.isEmpty ? "Enter value" : label))
                        }
                        i = template.index(after: closeIdx)
                        continue
                    }
                }
                i = next
            } else if ch == "}" {
                if next < template.endIndex && template[next] == "}" {
                    i = template.index(after: next)
                    continue
                }
                i = next
            } else {
                i = next
            }
        }
        return found
    }

    /// Escape a string for safe inclusion inside POSIX double quotes.
    package static func escapeForDoubleQuotes(_ value: String) -> String {
        var result = ""
        result.reserveCapacity(value.count)
        for ch in value {
            switch ch {
            case "\\", "\"", "$", "`":
                result.append("\\")
                result.append(ch)
            default:
                result.append(ch)
            }
        }
        return result
    }

    /// Single-quote a string safely for POSIX shells.
    package static func shellSingleQuote(_ value: String) -> String {
        "'" + value.replacingOccurrences(of: "'", with: "'\\''") + "'"
    }

    // MARK: - Private

    private struct Token: Sendable {
        let raw: String
        let name: String
        let argument: String
    }

    private static func parseToken(raw: String, inside: String) -> Token? {
        guard !inside.isEmpty else { return nil }
        let parts = inside.split(separator: ":", maxSplits: 1, omittingEmptySubsequences: false)
        let name = String(parts[0])
        guard !name.isEmpty,
              name.allSatisfy({ ($0 >= "a" && $0 <= "z") || ($0 >= "A" && $0 <= "Z") || $0 == "~" }) else {
            return nil
        }
        let argument = parts.count == 2 ? String(parts[1]) : ""
        return Token(raw: raw, name: name, argument: argument)
    }

    private static func expandToken(_ token: Token, context: ExpansionContext) -> String {
        switch token.name {
        case "f":
            return context.selectedEntries.first?.name ?? ""

        case "F":
            let names = context.selectedEntries.map(\.name)
            return names.isEmpty ? "" : names.map { "\"\(escapeForDoubleQuotes($0))\"" }.joined(separator: " ")

        case "p":
            return context.selectedEntries.first?.url.path ?? ""

        case "P":
            let paths = context.selectedEntries.map { $0.url.path }
            return paths.isEmpty ? "" : paths.map { "\"\(escapeForDoubleQuotes($0))\"" }.joined(separator: " ")

        case "s":
            return context.sourceDirectory.path

        case "d":
            return context.destinationDirectory?.path ?? ""

        case "n":
            return context.sourceDirectory.lastPathComponent

        case "e":
            if let first = context.selectedEntries.first {
                let ext = (first.url.path as NSString).pathExtension
                return ext.isEmpty ? "" : "." + ext
            }
            return ""

        case "b":
            if let first = context.selectedEntries.first {
                let filename = first.url.lastPathComponent
                let ext = (filename as NSString).pathExtension
                let base = ext.isEmpty ? filename : String(filename.dropLast(ext.count + 1))
                return base
            }
            return ""

        case "~":
#if os(iOS) || os(tvOS) || os(watchOS)
            return NSHomeDirectory()
#else
            return FileManager.default.homeDirectoryForCurrentUser.path
#endif

        case "v":
            return context.variables[token.argument] ?? ""

        case "r":
            return context.promptResponses[token.raw]
                ?? context.promptResponses[token.argument]
                ?? ""

        default:
            return token.raw
        }
    }
}
