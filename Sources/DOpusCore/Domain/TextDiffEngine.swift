import Foundation

package enum DiffRowKind: String, Sendable, Equatable {
    case unchanged
    case added
    case removed
    case changed
}

package struct DiffRow: Identifiable, Sendable, Equatable {
    package let id: Int
    package let leftLineNumber: Int?
    package let rightLineNumber: Int?
    package let leftText: String
    package let rightText: String
    package let kind: DiffRowKind

    package init(
        id: Int,
        leftLineNumber: Int?,
        rightLineNumber: Int?,
        leftText: String,
        rightText: String,
        kind: DiffRowKind
    ) {
        self.id = id
        self.leftLineNumber = leftLineNumber
        self.rightLineNumber = rightLineNumber
        self.leftText = leftText
        self.rightText = rightText
        self.kind = kind
    }
}

package struct DiffSummary: Sendable, Equatable {
    package let added: Int
    package let removed: Int
    package let changed: Int

    package var totalChanges: Int { added + removed + changed }

    package init(added: Int, removed: Int, changed: Int) {
        self.added = added
        self.removed = removed
        self.changed = changed
    }
}

package struct TextDiffResult: Sendable, Equatable {
    package let rows: [DiffRow]
    package let summary: DiffSummary

    package init(rows: [DiffRow], summary: DiffSummary) {
        self.rows = rows
        self.summary = summary
    }
}

package enum TextDiffError: LocalizedError, Sendable, Equatable {
    case binaryFile(URL)
    case fileTooLarge(URL, byteCount: Int, maxBytes: Int)
    case unreadableEncoding(URL)
    case tooManyLines(leftCount: Int, rightCount: Int, maxLines: Int)

    package var errorDescription: String? {
        switch self {
        case .binaryFile(let url):
            return "Cannot compare binary file: \(url.lastPathComponent)"
        case .fileTooLarge(let url, let byteCount, let maxBytes):
            let sizeText = ByteCountFormatter.string(fromByteCount: Int64(byteCount), countStyle: .file)
            let limitText = ByteCountFormatter.string(fromByteCount: Int64(maxBytes), countStyle: .file)
            return "\(url.lastPathComponent) (\(sizeText)) exceeds the \(limitText) diff size limit."
        case .unreadableEncoding(let url):
            return "\(url.lastPathComponent) is not valid UTF-8 text."
        case .tooManyLines(let leftCount, let rightCount, let maxLines):
            return "Diff too large (\(leftCount) vs \(rightCount) differing lines; limit is \(maxLines))."
        }
    }
}

package enum TextDiffEngine {
    /// Safety cap for the differing region passed to `CollectionDifference` so very large files remain responsive.
    package static let defaultMaxDiffLines = 25_000

    /// Compute a line-level side-by-side diff using Swift's `CollectionDifference`.
    /// Adjacent remove+insert runs are collapsed into paired `.changed` rows.
    package static func diff(
        left: String,
        right: String,
        ignoreWhitespace: Bool = false,
        ignoreCase: Bool = false
    ) -> TextDiffResult {
        let leftLines = splitNormalizedLines(left)
        let rightLines = splitNormalizedLines(right)

        if leftLines.isEmpty && rightLines.isEmpty {
            return TextDiffResult(rows: [], summary: DiffSummary(added: 0, removed: 0, changed: 0))
        }

        let leftKeys = leftLines.map { normalizedKey($0, ignoreWhitespace: ignoreWhitespace, ignoreCase: ignoreCase) }
        let rightKeys = rightLines.map { normalizedKey($0, ignoreWhitespace: ignoreWhitespace, ignoreCase: ignoreCase) }

        // Trim identical prefix and suffix to shrink the slice passed to CollectionDifference.
        var prefixCount = 0
        let minCount = min(leftKeys.count, rightKeys.count)
        while prefixCount < minCount && leftKeys[prefixCount] == rightKeys[prefixCount] {
            prefixCount += 1
        }

        var suffixCount = 0
        let maxSuffix = minCount - prefixCount
        while suffixCount < maxSuffix &&
            leftKeys[leftKeys.count - 1 - suffixCount] == rightKeys[rightKeys.count - 1 - suffixCount] {
            suffixCount += 1
        }

        let leftMidRange = prefixCount..<(leftLines.count - suffixCount)
        let rightMidRange = prefixCount..<(rightLines.count - suffixCount)

        var rows: [DiffRow] = []
        rows.reserveCapacity(max(leftLines.count, rightLines.count))

        var added = 0
        var removed = 0
        var changed = 0

        // Prefix (unchanged)
        for i in 0..<prefixCount {
            rows.append(
                DiffRow(
                    id: rows.count,
                    leftLineNumber: i + 1,
                    rightLineNumber: i + 1,
                    leftText: leftLines[i],
                    rightText: rightLines[i],
                    kind: .unchanged
                )
            )
        }

        // Middle (differing)
        if !leftMidRange.isEmpty || !rightMidRange.isEmpty {
            let leftMidKeys = Array(leftKeys[leftMidRange])
            let rightMidKeys = Array(rightKeys[rightMidRange])

            if leftMidKeys.count > defaultMaxDiffLines || rightMidKeys.count > defaultMaxDiffLines {
                // Fallback aligned comparison to guarantee responsiveness on huge completely-different inputs.
                let pairCount = min(leftMidRange.count, rightMidRange.count)
                for offset in 0..<pairCount {
                    let li = leftMidRange.lowerBound + offset
                    let ri = rightMidRange.lowerBound + offset
                    let same = leftKeys[li] == rightKeys[ri]
                    rows.append(
                        DiffRow(
                            id: rows.count,
                            leftLineNumber: li + 1,
                            rightLineNumber: ri + 1,
                            leftText: leftLines[li],
                            rightText: rightLines[ri],
                            kind: same ? .unchanged : .changed
                        )
                    )
                    if !same { changed += 1 }
                }
                if leftMidRange.count > pairCount {
                    for li in (leftMidRange.lowerBound + pairCount)..<leftMidRange.upperBound {
                        rows.append(
                            DiffRow(
                                id: rows.count,
                                leftLineNumber: li + 1,
                                rightLineNumber: nil,
                                leftText: leftLines[li],
                                rightText: "",
                                kind: .removed
                            )
                        )
                        removed += 1
                    }
                }
                if rightMidRange.count > pairCount {
                    for ri in (rightMidRange.lowerBound + pairCount)..<rightMidRange.upperBound {
                        rows.append(
                            DiffRow(
                                id: rows.count,
                                leftLineNumber: nil,
                                rightLineNumber: ri + 1,
                                leftText: "",
                                rightText: rightLines[ri],
                                kind: .added
                            )
                        )
                        added += 1
                    }
                }
            } else {
                let difference = rightMidKeys.difference(from: leftMidKeys)

                var removedOffsets = Set<Int>()
                for change in difference.removals {
                    if case let .remove(offset, _, _) = change {
                        removedOffsets.insert(offset)
                    }
                }

                var insertedOffsets = Set<Int>()
                for change in difference.insertions {
                    if case let .insert(offset, _, _) = change {
                        insertedOffsets.insert(offset)
                    }
                }

                var li = 0
                var ri = 0
                while li < leftMidKeys.count || ri < rightMidKeys.count {
                    var remBatch: [(lineNumber: Int, text: String)] = []
                    while li < leftMidKeys.count && removedOffsets.contains(li) {
                        let absLeft = leftMidRange.lowerBound + li
                        remBatch.append((absLeft + 1, leftLines[absLeft]))
                        li += 1
                    }

                    var insBatch: [(lineNumber: Int, text: String)] = []
                    while ri < rightMidKeys.count && insertedOffsets.contains(ri) {
                        let absRight = rightMidRange.lowerBound + ri
                        insBatch.append((absRight + 1, rightLines[absRight]))
                        ri += 1
                    }

                    if !remBatch.isEmpty || !insBatch.isEmpty {
                        let pairCount = min(remBatch.count, insBatch.count)
                        for idx in 0..<pairCount {
                            rows.append(
                                DiffRow(
                                    id: rows.count,
                                    leftLineNumber: remBatch[idx].lineNumber,
                                    rightLineNumber: insBatch[idx].lineNumber,
                                    leftText: remBatch[idx].text,
                                    rightText: insBatch[idx].text,
                                    kind: .changed
                                )
                            )
                            changed += 1
                        }
                        if remBatch.count > pairCount {
                            for idx in pairCount..<remBatch.count {
                                rows.append(
                                    DiffRow(
                                        id: rows.count,
                                        leftLineNumber: remBatch[idx].lineNumber,
                                        rightLineNumber: nil,
                                        leftText: remBatch[idx].text,
                                        rightText: "",
                                        kind: .removed
                                    )
                                )
                                removed += 1
                            }
                        }
                        if insBatch.count > pairCount {
                            for idx in pairCount..<insBatch.count {
                                rows.append(
                                    DiffRow(
                                        id: rows.count,
                                        leftLineNumber: nil,
                                        rightLineNumber: insBatch[idx].lineNumber,
                                        leftText: "",
                                        rightText: insBatch[idx].text,
                                        kind: .added
                                    )
                                )
                                added += 1
                            }
                        }
                    } else if li < leftMidKeys.count && ri < rightMidKeys.count {
                        let absLeft = leftMidRange.lowerBound + li
                        let absRight = rightMidRange.lowerBound + ri
                        rows.append(
                            DiffRow(
                                id: rows.count,
                                leftLineNumber: absLeft + 1,
                                rightLineNumber: absRight + 1,
                                leftText: leftLines[absLeft],
                                rightText: rightLines[absRight],
                                kind: .unchanged
                            )
                        )
                        li += 1
                        ri += 1
                    }
                }
            }
        }

        // Suffix (unchanged)
        for offset in 0..<suffixCount {
            let li = leftLines.count - suffixCount + offset
            let ri = rightLines.count - suffixCount + offset
            rows.append(
                DiffRow(
                    id: rows.count,
                    leftLineNumber: li + 1,
                    rightLineNumber: ri + 1,
                    leftText: leftLines[li],
                    rightText: rightLines[ri],
                    kind: .unchanged
                )
            )
        }

        return TextDiffResult(
            rows: rows,
            summary: DiffSummary(added: added, removed: removed, changed: changed)
        )
    }

    /// Load two files from disk, validate size/binary/UTF-8 constraints, and compute their line-level diff.
    package static func diffFiles(
        leftURL: URL,
        rightURL: URL,
        maxBytes: Int = 2 * 1024 * 1024,
        ignoreWhitespace: Bool = false,
        ignoreCase: Bool = false
    ) async throws -> TextDiffResult {
        let task = Task.detached(priority: .userInitiated) {
            try Task.checkCancellation()
            let leftText = try loadTextFile(leftURL, maxBytes: maxBytes)
            try Task.checkCancellation()
            let rightText = try loadTextFile(rightURL, maxBytes: maxBytes)
            try Task.checkCancellation()

            let leftLines = splitNormalizedLines(leftText)
            let rightLines = splitNormalizedLines(rightText)
            if leftLines.count > defaultMaxDiffLines * 2 || rightLines.count > defaultMaxDiffLines * 2 {
                // Only reject if the differing region exceeds the safety cap.
                let minCount = min(leftLines.count, rightLines.count)
                var prefixCount = 0
                while prefixCount < minCount && leftLines[prefixCount] == rightLines[prefixCount] {
                    prefixCount += 1
                }
                var suffixCount = 0
                let maxSuffix = minCount - prefixCount
                while suffixCount < maxSuffix &&
                    leftLines[leftLines.count - 1 - suffixCount] == rightLines[rightLines.count - 1 - suffixCount] {
                    suffixCount += 1
                }
                let leftDiffCount = leftLines.count - prefixCount - suffixCount
                let rightDiffCount = rightLines.count - prefixCount - suffixCount
                if leftDiffCount > defaultMaxDiffLines || rightDiffCount > defaultMaxDiffLines {
                    throw TextDiffError.tooManyLines(
                        leftCount: leftDiffCount,
                        rightCount: rightDiffCount,
                        maxLines: defaultMaxDiffLines
                    )
                }
            }

            return diff(
                left: leftText,
                right: rightText,
                ignoreWhitespace: ignoreWhitespace,
                ignoreCase: ignoreCase
            )
        }

        return try await withTaskCancellationHandler {
            try await task.value
        } onCancel: {
            task.cancel()
        }
    }

    private static func loadTextFile(_ url: URL, maxBytes: Int) throws -> String {
        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }

        let data = try handle.read(upToCount: maxBytes + 1) ?? Data()
        if data.count > maxBytes {
            throw TextDiffError.fileTooLarge(url, byteCount: data.count, maxBytes: maxBytes)
        }
        if data.contains(0x00) {
            throw TextDiffError.binaryFile(url)
        }
        guard let text = String(data: data, encoding: .utf8) else {
            throw TextDiffError.unreadableEncoding(url)
        }
        return text
    }

    private static func splitNormalizedLines(_ text: String) -> [String] {
        guard !text.isEmpty else { return [] }
        var normalized = text
            .replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")
        if normalized.hasSuffix("\n") {
            normalized.removeLast()
        }
        return normalized.split(separator: "\n", omittingEmptySubsequences: false).map(String.init)
    }

    private static func normalizedKey(_ line: String, ignoreWhitespace: Bool, ignoreCase: Bool) -> String {
        var result = line
        if ignoreWhitespace {
            result = result.filter { !$0.isWhitespace }
        }
        if ignoreCase {
            result = result.lowercased()
        }
        return result
    }
}
