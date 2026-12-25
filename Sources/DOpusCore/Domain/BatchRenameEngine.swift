import Foundation
#if canImport(Darwin)
import Darwin
#endif

package enum RenameCaseTransform: String, CaseIterable, Codable, Sendable, Identifiable {
    case unchanged = "Unchanged"
    case lowercase = "lowercase"
    case uppercase = "UPPERCASE"
    case titleCase = "Title Case"

    package var id: String { rawValue }
}

package struct BatchRenameRule: Sendable, Equatable {
    /// Supports `[N]` (stem without extension), `[E]` (extension without dot),
    /// `[C]` (zero-padded counter), and `[P]` (parent folder name).
    package var pattern: String = "[N]"
    package var findText: String = ""
    package var replaceText: String = ""
    package var useRegex: Bool = false
    package var caseSensitive: Bool = false
    package var prefix: String = ""
    package var suffix: String = ""
    package var extensionOverride: String = ""
    package var caseTransform: RenameCaseTransform = .unchanged
    package var counterStart: Int = 1
    package var counterStep: Int = 1
    package var counterPadding: Int = 2

    package init(
        pattern: String = "[N]",
        findText: String = "",
        replaceText: String = "",
        useRegex: Bool = false,
        caseSensitive: Bool = false,
        prefix: String = "",
        suffix: String = "",
        extensionOverride: String = "",
        caseTransform: RenameCaseTransform = .unchanged,
        counterStart: Int = 1,
        counterStep: Int = 1,
        counterPadding: Int = 2
    ) {
        self.pattern = pattern
        self.findText = findText
        self.replaceText = replaceText
        self.useRegex = useRegex
        self.caseSensitive = caseSensitive
        self.prefix = prefix
        self.suffix = suffix
        self.extensionOverride = extensionOverride
        self.caseTransform = caseTransform
        self.counterStart = counterStart
        self.counterStep = counterStep
        self.counterPadding = counterPadding
    }
}

package struct BatchRenamePreviewItem: Identifiable, Sendable, Equatable {
    package let id: String
    package let sourceURL: URL
    package let originalName: String
    package let proposedName: String
    package let destinationURL: URL
    package let conflict: String?
    package let changed: Bool

    package init(
        sourceURL: URL,
        originalName: String,
        proposedName: String,
        destinationURL: URL,
        conflict: String?,
        changed: Bool
    ) {
        self.id = sourceURL.path
        self.sourceURL = sourceURL
        self.originalName = originalName
        self.proposedName = proposedName
        self.destinationURL = destinationURL
        self.conflict = conflict
        self.changed = changed
    }
}

package struct BatchRenameRecord: Sendable {
    package let pairs: [(from: URL, to: URL)]

    package init(pairs: [(from: URL, to: URL)]) {
        self.pairs = pairs
    }
}

package enum BatchRenameError: LocalizedError, Sendable {
    case conflictsPresent(String)
    case nothingToRename
    case invalidRegex(String)

    package var errorDescription: String? {
        switch self {
        case .conflictsPresent(let detail):
            return "Cannot apply rename due to conflicts: \(detail)"
        case .nothingToRename:
            return "No files would be renamed."
        case .invalidRegex(let message):
            return "Invalid regular expression: \(message)"
        }
    }
}

package enum BatchRenameEngine {
    package static func preview(urls: [URL], rule: BatchRenameRule) -> [BatchRenamePreviewItem] {
        let fm = FileManager.default
        var caseSensitiveCache: [String: Bool] = [:]

        func isCaseSensitive(directory: URL) -> Bool {
            let key = directory.standardizedFileURL.path
            if let cached = caseSensitiveCache[key] { return cached }
            let sensitive = (try? directory.resourceValues(forKeys: [.volumeSupportsCaseSensitiveNamesKey]))?
                .volumeSupportsCaseSensitiveNames ?? false
            caseSensitiveCache[key] = sensitive
            return sensitive
        }

        func canonicalKey(for url: URL) -> String {
            let std = url.standardizedFileURL.path
            if isCaseSensitive(directory: url.deletingLastPathComponent()) {
                return std
            }
            return std.lowercased()
        }

        let sourcePathSet = Set(urls.map { canonicalKey(for: $0) })
        let sortedURLs = urls
        var proposedDestinations: [String: Int] = [:]
        var regexError: String?
        var compiledRegex: NSRegularExpression?

        if !rule.findText.isEmpty && rule.useRegex {
            var opts: NSRegularExpression.Options = []
            if !rule.caseSensitive { opts.insert(.caseInsensitive) }
            do {
                compiledRegex = try NSRegularExpression(pattern: rule.findText, options: opts)
            } catch {
                regexError = error.localizedDescription
            }
        }

        // First pass: compute proposed names and count duplicates per directory.
        var drafts: [(url: URL, original: String, proposed: String, destURL: URL, baseConflict: String?)] = []
        drafts.reserveCapacity(sortedURLs.count)

        let padding = max(1, min(10, rule.counterPadding))

        for (index, url) in sortedURLs.enumerated() {
            let parentURL = url.deletingLastPathComponent()
            let originalName = url.lastPathComponent
            let isDirectory = Self.isActualDirectory(at: url.path)
            let ext = isDirectory ? "" : url.pathExtension
            let stem: String = {
                if ext.isEmpty { return originalName }
                return String(originalName.dropLast(ext.count + 1))
            }()

            let counterValue = rule.counterStart + index * rule.counterStep
            let counterStr = String(format: "%0\(padding)d", counterValue)
            let parentName = parentURL.lastPathComponent

            var baseName = expandPattern(
                rule.pattern,
                stem: stem,
                ext: ext,
                counter: counterStr,
                parent: parentName
            )

            baseName = rule.prefix + baseName + rule.suffix

            if let regex = compiledRegex {
                let range = NSRange(baseName.startIndex..., in: baseName)
                baseName = regex.stringByReplacingMatches(in: baseName, options: [], range: range, withTemplate: rule.replaceText)
            } else if !rule.findText.isEmpty && !rule.useRegex {
                let compareOpts: String.CompareOptions = rule.caseSensitive ? [] : [.caseInsensitive]
                baseName = baseName.replacingOccurrences(of: rule.findText, with: rule.replaceText, options: compareOpts)
            }

            switch rule.caseTransform {
            case .unchanged:
                break
            case .lowercase:
                baseName = baseName.lowercased()
            case .uppercase:
                baseName = baseName.uppercased()
            case .titleCase:
                baseName = baseName.capitalized
            }

            let trimmedExtOverride = rule.extensionOverride
                .trimmingCharacters(in: .whitespacesAndNewlines)
                .trimmingCharacters(in: CharacterSet(charactersIn: "."))
            let finalExt = !trimmedExtOverride.isEmpty ? trimmedExtOverride : ext

            let proposedName: String
            if finalExt.isEmpty || (rule.pattern.contains("[E]") && trimmedExtOverride.isEmpty) {
                proposedName = baseName
            } else {
                proposedName = "\(baseName).\(finalExt)"
            }

            let destURL = parentURL.appendingPathComponent(proposedName)
            var conflict: String? = regexError
            if conflict == nil {
                if proposedName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    conflict = "Empty name"
                } else if proposedName == "." || proposedName == ".." {
                    conflict = "Reserved name"
                } else if proposedName.contains("/") || proposedName.contains(":") {
                    conflict = "Contains invalid character"
                }
            }

            proposedDestinations[canonicalKey(for: destURL), default: 0] += 1
            drafts.append((url, originalName, proposedName, destURL, conflict))
        }

        // Second pass: flag duplicate targets inside batch and collisions with existing non-batch files.
        return drafts.map { draft in
            let changed = draft.original != draft.proposed
            var conflict = draft.baseConflict
            let destKey = canonicalKey(for: draft.destURL)

            if conflict == nil && (proposedDestinations[destKey] ?? 0) > 1 {
                conflict = "Duplicate target name"
            }
            if conflict == nil && changed && !sourcePathSet.contains(destKey) && Self.entryExists(at: draft.destURL.path, fm: fm) {
                conflict = "File already exists"
            }

            return BatchRenamePreviewItem(
                sourceURL: draft.url,
                originalName: draft.original,
                proposedName: draft.proposed,
                destinationURL: draft.destURL,
                conflict: conflict,
                changed: changed
            )
        }
    }

    /// Single-pass scanner for `[N]`, `[E]`, `[C]`, and `[P]` so substituted filenames
    /// containing literal token text are never re-expanded.
    private static func expandPattern(
        _ pattern: String,
        stem: String,
        ext: String,
        counter: String,
        parent: String
    ) -> String {
        var out = ""
        out.reserveCapacity(pattern.count)
        var i = pattern.startIndex
        while i < pattern.endIndex {
            let remaining = pattern[i...]
            if remaining.hasPrefix("[N]") {
                out.append(stem)
                i = pattern.index(i, offsetBy: 3)
            } else if remaining.hasPrefix("[E]") {
                out.append(ext)
                i = pattern.index(i, offsetBy: 3)
            } else if remaining.hasPrefix("[C]") {
                out.append(counter)
                i = pattern.index(i, offsetBy: 3)
            } else if remaining.hasPrefix("[P]") {
                out.append(parent)
                i = pattern.index(i, offsetBy: 3)
            } else {
                out.append(pattern[i])
                i = pattern.index(after: i)
            }
        }
        return out
    }

    private static func isActualDirectory(at path: String) -> Bool {
        #if canImport(Darwin)
        var st = stat()
        guard lstat(path, &st) == 0 else { return false }
        return (st.st_mode & S_IFMT) == S_IFDIR
        #else
        var isDir: ObjCBool = false
        return FileManager.default.fileExists(atPath: path, isDirectory: &isDir) && isDir.boolValue
        #endif
    }

    private static func entryExists(at path: String, fm: FileManager) -> Bool {
        #if canImport(Darwin)
        var st = stat()
        return lstat(path, &st) == 0
        #else
        return fm.fileExists(atPath: path)
        #endif
    }

    package static func apply(_ items: [BatchRenamePreviewItem]) throws -> BatchRenameRecord {
        let toRename = items.filter(\.changed)
        guard !toRename.isEmpty else {
            throw BatchRenameError.nothingToRename
        }
        if let bad = toRename.first(where: { $0.conflict != nil }) {
            throw BatchRenameError.conflictsPresent("\(bad.proposedName): \(bad.conflict ?? "conflict")")
        }

        let pairs = toRename.map { (from: $0.sourceURL, to: $0.destinationURL) }
        try performTwoPhaseMove(pairs: pairs)
        return BatchRenameRecord(pairs: pairs)
    }

    package static func undo(_ record: BatchRenameRecord) throws {
        let reversed = record.pairs.map { (from: $0.to, to: $0.from) }
        try performTwoPhaseMove(pairs: reversed)
    }

    /// Two-phase rename via unique temp names so swapped/cyclic renames (`a↔b`) succeed cleanly.
    private static func performTwoPhaseMove(pairs: [(from: URL, to: URL)]) throws {
        let fm = FileManager.default
        var staged: [(temp: URL, original: URL, target: URL)] = []
        staged.reserveCapacity(pairs.count)

        do {
            for pair in pairs {
                let tempName = ".dopus-ren-\(UUID().uuidString)"
                let tempURL = pair.from.deletingLastPathComponent().appendingPathComponent(tempName)
                try fm.moveItem(at: pair.from, to: tempURL)
                staged.append((tempURL, pair.from, pair.to))
            }
        } catch {
            // Roll back phase 1.
            for item in staged.reversed() {
                try? fm.moveItem(at: item.temp, to: item.original)
            }
            throw error
        }

        var completed: [(temp: URL, original: URL, target: URL)] = []
        do {
            for item in staged {
                try fm.moveItem(at: item.temp, to: item.target)
                completed.append(item)
            }
        } catch {
            // Two-phase rollback: return completed targets to temps first so cyclic swaps never collide.
            for done in completed.reversed() {
                try? fm.moveItem(at: done.target, to: done.temp)
            }
            for item in staged.reversed() {
                try? fm.moveItem(at: item.temp, to: item.original)
            }
            throw error
        }
    }
}
