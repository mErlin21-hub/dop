import Foundation

/// Context provided to parameter expansion operations.
package struct ExpansionContext: Sendable {
    package let selectedEntries: [FileEntry]
    package let sourceDirectory: URL
    package let destinationDirectory: URL?
    package let variables: [String: String]

    package init(
        selectedEntries: [FileEntry] = [],
        sourceDirectory: URL,
        destinationDirectory: URL? = nil,
        variables: [String: String] = [:]
    ) {
        self.selectedEntries = selectedEntries
        self.sourceDirectory = sourceDirectory
        self.destinationDirectory = destinationDirectory
        self.variables = variables
    }
}

/// Expands template strings containing parameter tokens like {f}, {F}, {s}, {d}, {e}, {b}, etc.
package struct ParameterExpander {

    /// Expand all tokens in a template string given a context.
    ///
    /// Supported tokens:
    /// - `{f}` — single selected filename (or empty if none selected)
    /// - `{F}` — all selected filenames space-separated and quoted
    /// - `{p}` — single selected full path (or empty if none selected)
    /// - `{P}` — all selected full paths space-separated and quoted
    /// - `{s}` — source directory path
    /// - `{d}` — destination directory path (or empty if not set)
    /// - `{n}` — last path component of source directory (volume/folder name)
    /// - `{e}` — file extension of first selected item (dot included)
    /// - `{b}` — basename without extension of first selected item
    /// - `{~}` — home directory path
    /// - `{{` — escaped left brace (literal `{`)
    /// - `}}` — escaped right brace (literal `}`)
    package static func expand(
        template: String,
        context: ExpansionContext
    ) throws -> String {
        var result = template
        
        // Process escape sequences first (preserve them as placeholders)
        let lbracePlaceholder = "\u{FEFF}LBRACE\u{FEFF}"
        let rbracePlaceholder = "\u{FEFF}RBRACE\u{FEFF}"
        result = result.replacingOccurrences(of: "{{", with: lbracePlaceholder)
        result = result.replacingOccurrences(of: "}}", with: rbracePlaceholder)
        
        // Parse and expand tokens
        let tokens = try parseTokens(from: result)
        for token in tokens {
            let expanded = try expandToken(token, context: context)
            result = result.replacingOccurrences(of: token.raw, with: expanded)
        }
        
        // Restore escaped braces
        result = result.replacingOccurrences(of: lbracePlaceholder, with: "{")
        result = result.replacingOccurrences(of: rbracePlaceholder, with: "}")
        
        return result
    }

    // MARK: - Private

    private struct Token: Sendable {
        let raw: String      // e.g. "{f}" or "{v:myvar}"
        let name: String     // e.g. "f" or "v"
        let argument: String // e.g. "myvar" or ""
    }

    /// Extract all {token} patterns from a string.
    private static func parseTokens(from template: String) throws -> [Token] {
        var tokens: [Token] = []
        let pattern = try NSRegularExpression(pattern: "\\{([a-zA-Z]+)(?::([^}]*))?\\}", options: [])
        let range = NSRange(template.startIndex..., in: template)
        
        for match in pattern.matches(in: template, options: [], range: range) {
            if let nameRange = Range(match.range(at: 1), in: template),
               let fullRange = Range(match.range(at: 0), in: template) {
                let name = String(template[nameRange])
                let argument = match.range(at: 2).location != NSNotFound && match.range(at: 2).length > 0
                    ? String(template[Range(match.range(at: 2), in: template)!])
                    : ""
                let raw = String(template[fullRange])
                tokens.append(Token(raw: raw, name: name, argument: argument))
            }
        }
        
        return tokens
    }

    /// Expand a single token based on its name.
    private static func expandToken(_ token: Token, context: ExpansionContext) throws -> String {
        switch token.name {
        case "f":
            return context.selectedEntries.first?.name ?? ""

        case "F":
            let names = context.selectedEntries.map(\.name)
            return names.isEmpty ? "" : names.map { "\"\($0)\"" }.joined(separator: " ")

        case "p":
            return context.selectedEntries.first?.url.path ?? ""

        case "P":
            let paths = context.selectedEntries.map { $0.url.path }
            return paths.isEmpty ? "" : paths.map { "\"\($0)\"" }.joined(separator: " ")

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
            // User variable — {v:varname}
            return context.variables[token.argument] ?? ""

        default:
            // Unknown token — leave it as-is
            return token.raw
        }
    }
}
