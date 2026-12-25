import Foundation
#if canImport(Darwin)
import Darwin
#endif

package enum CompareStatus: String, CaseIterable, Sendable {
    case leftOnly
    case rightOnly
    case leftNewer
    case rightNewer
    case different
    case identical
}

package struct CompareEntry: Identifiable, Sendable {
    package let id: String
    package let name: String
    package let isDirectory: Bool
    package let leftEntry: FileEntry?
    package let rightEntry: FileEntry?
    package let status: CompareStatus

    package init(
        name: String,
        isDirectory: Bool,
        leftEntry: FileEntry?,
        rightEntry: FileEntry?,
        status: CompareStatus
    ) {
        self.id = name
        self.name = name
        self.isDirectory = isDirectory
        self.leftEntry = leftEntry
        self.rightEntry = rightEntry
        self.status = status
    }
}

package enum DirectoryCompareEngine {
    /// Default patterns excluded during directory comparison.
    package static let defaultExcludePatterns: [String] = [".git", ".DS_Store"]

    /// Compare entries in two directories by name (or relative POSIX path when `recursive` is true),
    /// size, modification date, and optional SHA-256 hash.
    package static func compare(
        leftDir: URL,
        rightDir: URL,
        includeHidden: Bool = false,
        verifyChecksum: Bool = false,
        recursive: Bool = false,
        excludePatterns: [String] = [".git", ".DS_Store"]
    ) async throws -> [CompareEntry] {
        try Task.checkCancellation()

        let activePatterns = excludePatterns
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }

        let leftByPath: [String: FileEntry]
        let rightByPath: [String: FileEntry]

        if recursive {
            async let leftMap = collectRecursive(
                rootDir: leftDir,
                includeHidden: includeHidden,
                excludePatterns: activePatterns
            )
            async let rightMap = collectRecursive(
                rootDir: rightDir,
                includeHidden: includeHidden,
                excludePatterns: activePatterns
            )
            (leftByPath, rightByPath) = try await (leftMap, rightMap)
        } else {
            let fs = FileSystemActor()
            async let leftList = fs.listDirectory(leftDir, includeHidden: includeHidden)
            async let rightList = fs.listDirectory(rightDir, includeHidden: includeHidden)
            let (leftEntries, rightEntries) = try await (leftList, rightList)

            var lMap: [String: FileEntry] = [:]
            lMap.reserveCapacity(leftEntries.count)
            for entry in leftEntries where !matchesExcludePattern(entry.name, patterns: activePatterns) {
                lMap[entry.name] = entry
            }

            var rMap: [String: FileEntry] = [:]
            rMap.reserveCapacity(rightEntries.count)
            for entry in rightEntries where !matchesExcludePattern(entry.name, patterns: activePatterns) {
                rMap[entry.name] = entry
            }

            leftByPath = lMap
            rightByPath = rMap
        }

        let allPaths = Set(leftByPath.keys).union(rightByPath.keys)
        var results: [CompareEntry] = []
        results.reserveCapacity(allPaths.count)

        for relPath in allPaths {
            try Task.checkCancellation()
            let left = leftByPath[relPath]
            let right = rightByPath[relPath]
            let isDir = left?.isDirectory ?? right?.isDirectory ?? false

            let status: CompareStatus
            if let l = left, let r = right {
                if l.isDirectory != r.isDirectory {
                    status = .different
                } else if l.isDirectory && r.isDirectory {
                    status = .identical
                } else if l.size != r.size {
                    status = compareDates(left: l.modificationDate, right: r.modificationDate, fallback: .different)
                } else if verifyChecksum {
                    try Task.checkCancellation()
                    async let lhTask = FileInspectorService.sha256(for: l.url)
                    async let rhTask = FileInspectorService.sha256(for: r.url)
                    do {
                        let (lh, rh) = try await (lhTask, rhTask)
                        if lh == rh {
                            status = .identical
                        } else {
                            status = compareDates(left: l.modificationDate, right: r.modificationDate, fallback: .different)
                        }
                    } catch is CancellationError {
                        throw CancellationError()
                    } catch {
                        status = compareDates(left: l.modificationDate, right: r.modificationDate, fallback: .different)
                    }
                } else {
                    status = compareDates(left: l.modificationDate, right: r.modificationDate, fallback: .identical)
                }
            } else if left != nil {
                status = .leftOnly
            } else {
                status = .rightOnly
            }

            results.append(
                CompareEntry(
                    name: relPath,
                    isDirectory: isDir,
                    leftEntry: left,
                    rightEntry: right,
                    status: status
                )
            )
        }

        return results.sorted { lhs, rhs in
            if lhs.isDirectory != rhs.isDirectory {
                return lhs.isDirectory && !rhs.isDirectory
            }
            return lhs.name.localizedCaseInsensitiveCompare(rhs.name) == .orderedAscending
        }
    }

    /// Returns `true` if `relativePath`, its filename, or any path component matches any glob pattern in `patterns`.
    package static func matchesExcludePattern(_ relativePath: String, patterns: [String]) -> Bool {
        let activePatterns = patterns
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        guard !activePatterns.isEmpty else { return false }

        var normalized = relativePath.replacingOccurrences(of: "\\", with: "/")
        while normalized.hasPrefix("./") {
            normalized.removeFirst(2)
        }
        while normalized.hasPrefix("/") {
            normalized.removeFirst()
        }
        while normalized.hasSuffix("/") {
            normalized.removeLast()
        }
        guard !normalized.isEmpty else { return false }

        let components = normalized.split(separator: "/").map(String.init)
        let fileName = components.last ?? normalized

        for pattern in activePatterns {
            if FileTypeMatcher.globMatches(pattern: pattern, string: normalized) {
                return true
            }
            if FileTypeMatcher.globMatches(pattern: pattern, string: fileName) {
                return true
            }
            for component in components where FileTypeMatcher.globMatches(pattern: pattern, string: component) {
                return true
            }
        }
        return false
    }

    /// Returns URLs to delete (trash) when mirroring in the given direction:
    /// - `mirrorLeftToRight == true`: `rightOnly` entries
    /// - `mirrorLeftToRight == false`: `leftOnly` entries
    package static func orphanURLs(in entries: [CompareEntry], mirrorLeftToRight: Bool) -> [URL] {
        if mirrorLeftToRight {
            return entries
                .filter { $0.status == .rightOnly }
                .compactMap { $0.rightEntry?.url }
        } else {
            return entries
                .filter { $0.status == .leftOnly }
                .compactMap { $0.leftEntry?.url }
        }
    }

    private static func collectRecursive(
        rootDir: URL,
        includeHidden: Bool,
        excludePatterns: [String]
    ) async throws -> [String: FileEntry] {
        try await Task.detached(priority: .userInitiated) {
            var map: [String: FileEntry] = [:]
            try enumerateDirectorySync(
                dirURL: rootDir,
                prefix: "",
                includeHidden: includeHidden,
                excludePatterns: excludePatterns,
                into: &map
            )
            return map
        }.value
    }

    private static func enumerateDirectorySync(
        dirURL: URL,
        prefix: String,
        includeHidden: Bool,
        excludePatterns: [String],
        into map: inout [String: FileEntry]
    ) throws {
        try Task.checkCancellation()

        let fm = FileManager.default
        var keys: Set<URLResourceKey> = [
            .isDirectoryKey,
            .isSymbolicLinkKey,
            .contentTypeKey,
            .fileSizeKey,
            .contentModificationDateKey,
            .creationDateKey
        ]
        #if os(macOS)
        keys.insert(.tagNamesKey)
        #endif

        let options: FileManager.DirectoryEnumerationOptions = includeHidden
            ? [.skipsPackageDescendants]
            : [.skipsPackageDescendants, .skipsHiddenFiles]

        let urls = try fm.contentsOfDirectory(
            at: dirURL,
            includingPropertiesForKeys: Array(keys),
            options: options
        )

        for fileURL in urls {
            try Task.checkCancellation()
            let name = fileURL.lastPathComponent
            let relPath = prefix.isEmpty ? name : "\(prefix)/\(name)"

            if matchesExcludePattern(relPath, patterns: excludePatterns) {
                continue
            }

            guard let values = try? fileURL.resourceValues(forKeys: keys) else { continue }
            var st = stat()
            let hasStat = lstat(fileURL.path, &st) == 0
            let perms: Int? = hasStat ? Int(st.st_mode & 0o777) : nil
            let isSymlink = values.isSymbolicLink == true || (hasStat && (st.st_mode & S_IFMT) == S_IFLNK)
            var isDir = values.isDirectory ?? false
            if isSymlink {
                var targetStat = stat()
                if stat(fileURL.path, &targetStat) == 0 && (targetStat.st_mode & S_IFMT) == S_IFDIR {
                    isDir = true
                }
            }

            #if os(macOS)
            let tags = values.tagNames ?? []
            #else
            let tags: [String] = []
            #endif

            let entry = FileEntry(
                url: fileURL,
                isDirectory: isDir,
                size: Int64(values.fileSize ?? 0),
                modificationDate: values.contentModificationDate,
                contentType: values.contentType ?? (isDir ? .folder : .data),
                creationDate: values.creationDate,
                posixPermissions: perms,
                tags: tags
            )
            map[relPath] = entry

            // Descend into real directories only (never follow symlinked directories).
            if isDir && !isSymlink {
                try enumerateDirectorySync(
                    dirURL: fileURL,
                    prefix: relPath,
                    includeHidden: includeHidden,
                    excludePatterns: excludePatterns,
                    into: &map
                )
            }
        }
    }

    private static func compareDates(left: Date?, right: Date?, fallback: CompareStatus) -> CompareStatus {
        guard let l = left, let r = right else { return fallback }
        let delta = l.timeIntervalSince(r)
        if abs(delta) <= 1.5 {
            return fallback
        }
        return delta > 0 ? .leftNewer : .rightNewer
    }
}
