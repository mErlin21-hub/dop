import Foundation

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
    /// Compare entries in two directories by name, size, modification date, and optional SHA-256 hash.
    package static func compare(
        leftDir: URL,
        rightDir: URL,
        includeHidden: Bool = false,
        verifyChecksum: Bool = false
    ) async throws -> [CompareEntry] {
        let fs = FileSystemActor()
        async let leftList = fs.listDirectory(leftDir, includeHidden: includeHidden)
        async let rightList = fs.listDirectory(rightDir, includeHidden: includeHidden)
        let (leftEntries, rightEntries) = try await (leftList, rightList)

        let leftByName = Dictionary(uniqueKeysWithValues: leftEntries.map { ($0.name, $0) })
        let rightByName = Dictionary(uniqueKeysWithValues: rightEntries.map { ($0.name, $0) })
        let allNames = Set(leftByName.keys).union(rightByName.keys)

        var results: [CompareEntry] = []
        results.reserveCapacity(allNames.count)

        for name in allNames {
            try Task.checkCancellation()
            let left = leftByName[name]
            let right = rightByName[name]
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
                    name: name,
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

    private static func compareDates(left: Date?, right: Date?, fallback: CompareStatus) -> CompareStatus {
        guard let l = left, let r = right else { return fallback }
        let delta = l.timeIntervalSince(r)
        if abs(delta) <= 1.5 {
            return fallback
        }
        return delta > 0 ? .leftNewer : .rightNewer
    }
}
