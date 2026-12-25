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
        guard !entry.isDirectory, !entry.isParentNavigation else { return false }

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
        return ["zip", "tar", "gz", "bz2", "xz", "7z", "rar", "lha", "sit", "tgz", "tbz2", "tbz", "txz"].contains(ext)
    }

    /// Check if file matches all conditions (empty conditions never match).
    private func allConditionsMet(entry: FileEntry, conditions: [MatchCondition]) -> Bool {
        guard !conditions.isEmpty else { return false }
        return conditions.allSatisfy { condition in
            matchesCondition(entry: entry, condition: condition)
        }
    }

    /// Check if file matches a single condition
    private func matchesCondition(entry: FileEntry, condition: MatchCondition) -> Bool {
        switch condition {
        case .contentType(let typeIdentifier):
            guard let targetType = UTType(typeIdentifier) else { return false }
            return entry.contentType.identifier == typeIdentifier ||
                entry.contentType.conforms(to: targetType)

        case .filenameGlob(let pattern):
            return globMatches(pattern: pattern, string: entry.name)

        case .hasExtension(let ext):
            let cleaned = ext.trimmingCharacters(in: CharacterSet(charactersIn: ".")).lowercased()
            guard !cleaned.isEmpty else { return false }
            return entry.url.pathExtension.lowercased() == cleaned

        case .sizeRange(let range):
            return range.contains(entry.size)

        case .dateRange(let range):
            guard let modDate = entry.modificationDate else { return false }
            return range.contains(modDate)
        }
    }

    /// Iterative case-insensitive glob matching supporting `*` and `?` in O(N*M) worst-case time.
    private func globMatches(pattern: String, string: String) -> Bool {
        let p = Array(pattern.lowercased())
        let s = Array(string.lowercased())
        var pIdx = 0
        var sIdx = 0
        var starIdx: Int?
        var matchIdx = 0

        while sIdx < s.count {
            if pIdx < p.count && (p[pIdx] == "?" || p[pIdx] == s[sIdx]) {
                pIdx += 1
                sIdx += 1
            } else if pIdx < p.count && p[pIdx] == "*" {
                starIdx = pIdx
                matchIdx = sIdx
                pIdx += 1
            } else if let star = starIdx {
                pIdx = star + 1
                matchIdx += 1
                sIdx = matchIdx
            } else {
                return false
            }
        }

        while pIdx < p.count && p[pIdx] == "*" {
            pIdx += 1
        }

        return pIdx == p.count
    }
}
