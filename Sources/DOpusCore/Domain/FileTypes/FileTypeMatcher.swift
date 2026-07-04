import Foundation
import UniformTypeIdentifiers

/// Matches files against rules and determines actions
package final class FileTypeMatcher: Sendable {
    private let rules: [FileTypeRule]

    package init(rules: [FileTypeRule] = []) {
        self.rules = rules.filter { $0.isEnabled }.sorted { $0.priority > $1.priority }
    }

    /// Find the first rule that matches this file entry
    package func findMatchingRule(for entry: FileEntry) -> FileTypeRule? {
        rules.first { rule in
            allConditionsMet(entry: entry, conditions: rule.conditions)
        }
    }

    /// Get the action to perform for a file
    package func getAction(for entry: FileEntry) -> FileTypeAction? {
        findMatchingRule(for: entry)?.action
    }

    /// Check if a file is likely an archive based on type or extension
    package func isArchive(_ entry: FileEntry) -> Bool {
        let archiveUTIs = [
            "com.pkware.zip-archive",
            "org.gnu.gnu-zip-archive",
            "com.apple.bom-archive",
            "public.tar-archive",
            "org.7-zip.7-zip-archive",
            "com.rar.archive"
        ]

        // Check by UTType
        if archiveUTIs.contains(entry.contentType.identifier) {
            return true
        }

        // Check by extension (fallback)
        let ext = entry.url.pathExtension.lowercased()
        return ["zip", "tar", "gz", "bz2", "xz", "7z", "rar", "lha", "sit"].contains(ext)
    }

    /// Check if file matches all conditions
    private func allConditionsMet(entry: FileEntry, conditions: [MatchCondition]) -> Bool {
        conditions.allSatisfy { condition in
            matchesCondition(entry: entry, condition: condition)
        }
    }

    /// Check if file matches a single condition
    private func matchesCondition(entry: FileEntry, condition: MatchCondition) -> Bool {
        switch condition {
        case .contentType(let typeIdentifier):
            return entry.contentType.identifier == typeIdentifier ||
                entry.contentType.conforms(to: UTType(typeIdentifier) ?? .data)

        case .filenameGlob(let pattern):
            return globMatches(pattern: pattern, string: entry.name)

        case .hasExtension(let ext):
            return entry.url.pathExtension.lowercased() == ext.lowercased()

        case .sizeRange(let range):
            return range.contains(entry.size)

        case .dateRange(let range):
            guard let modDate = entry.modificationDate else { return false }
            return range.contains(modDate)
        }
    }

    /// Simple glob pattern matching (supports * and ?)
    private func globMatches(pattern: String, string: String) -> Bool {
        let patternChars = Array(pattern)
        let stringChars = Array(string)
        var p = 0, s = 0

        while p < patternChars.count || s < stringChars.count {
            guard p < patternChars.count else { return s == stringChars.count }

            let pc = patternChars[p]

            if pc == "*" {
                // Wildcard: skip zero or more characters
                if p + 1 >= patternChars.count {
                    return true  // * at end matches rest
                }
                p += 1
                while s < stringChars.count {
                    if globMatches(pattern: String(patternChars[p...]), string: String(stringChars[s...])) {
                        return true
                    }
                    s += 1
                }
                return globMatches(pattern: String(patternChars[p...]), string: "")
            } else if pc == "?" {
                // Single character wildcard
                if s >= stringChars.count { return false }
                p += 1
                s += 1
            } else {
                // Literal character
                if s >= stringChars.count || stringChars[s].lowercased() != pc.lowercased() {
                    return false
                }
                p += 1
                s += 1
            }
        }

        return p == patternChars.count && s == stringChars.count
    }
}
