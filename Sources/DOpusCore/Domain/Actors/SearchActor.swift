import Foundation
import OSLog

/// Represents a line match from content search with surrounding context.
package struct SearchMatch: Sendable {
    package let file: FileEntry
    package let lineNumber: Int
    package let lineText: String
    package let context: [String]

    package init(file: FileEntry, lineNumber: Int, lineText: String, context: [String] = []) {
        self.file = file
        self.lineNumber = lineNumber
        self.lineText = lineText
        self.context = context
    }
}

/// Options for content-based search.
package struct SearchOptions: Sendable {
    package let caseSensitive: Bool
    package let wholeWords: Bool
    package let includeHidden: Bool
    package let followSymlinks: Bool
    package let contextLines: Int

    package init(
        caseSensitive: Bool = false,
        wholeWords: Bool = false,
        includeHidden: Bool = false,
        followSymlinks: Bool = false,
        contextLines: Int = 2
    ) {
        self.caseSensitive = caseSensitive
        self.wholeWords = wholeWords
        self.includeHidden = includeHidden
        self.followSymlinks = followSymlinks
        self.contextLines = contextLines
    }
}

/// Search actor supporting content-based recursive search.
/// Spotlight integration to follow after AsyncSequence infrastructure is in place.
package actor SearchActor {

    private let logger = Logger(subsystem: "com.rvandlik.dopus", category: "search")
    private let fileManager = FileManager.default

    package init() {}

    /// Search file contents recursively using regex pattern.
    /// Yields SearchMatch objects as they are found during traversal.
    package nonisolated func searchContent(
        pattern: String,
        in directory: URL,
        options: SearchOptions = SearchOptions()
    ) -> AsyncThrowingStream<SearchMatch, Error> {
        AsyncThrowingStream { continuation in
            Task.detached(priority: .userInitiated) { [weak self] in
                do {
                    guard let self else {
                        continuation.finish(throwing: CancellationError())
                        return
                    }

                    let regex = try NSRegularExpression(
                        pattern: pattern,
                        options: options.caseSensitive ? [] : [.caseInsensitive]
                    )

                    await self.searchDirectory(
                        directory,
                        regex: regex,
                        options: options,
                        continuation: continuation
                    )

                    continuation.finish()
                } catch {
                    continuation.finish(throwing: error)
                }
            }
        }
    }

    // MARK: - Private helpers

    private func searchDirectory(
        _ url: URL,
        regex: NSRegularExpression,
        options: SearchOptions,
        continuation: AsyncThrowingStream<SearchMatch, Error>.Continuation
    ) async {
        do {
            let contents = try fileManager.contentsOfDirectory(at: url, includingPropertiesForKeys: nil)

            for item in contents {
                let itemPath = item.path
                let fileName = item.lastPathComponent

                if !options.includeHidden && fileName.hasPrefix(".") {
                    continue
                }

                var isDir: ObjCBool = false
                guard fileManager.fileExists(atPath: itemPath, isDirectory: &isDir) else { continue }

                if isDir.boolValue {
                    if options.followSymlinks || !isSymlink(itemPath) {
                        await searchDirectory(item, regex: regex, options: options, continuation: continuation)
                    }
                } else {
                    await searchFile(item, regex: regex, options: options, continuation: continuation)
                }
            }
        } catch {
            logger.debug("error scanning directory: \(error.localizedDescription)")
        }
    }

    private func searchFile(
        _ url: URL,
        regex: NSRegularExpression,
        options: SearchOptions,
        continuation: AsyncThrowingStream<SearchMatch, Error>.Continuation
    ) async {
        do {
            let content = try String(contentsOf: url, encoding: .utf8)
            let lines = content.split(separator: "\n", omittingEmptySubsequences: false).map(String.init)

            let attrs = try fileManager.attributesOfItem(atPath: url.path)
            let size = (attrs[.size] as? NSNumber) ?? 0
            let modDate = attrs[.modificationDate] as? Date

            let entry = FileEntry(
                url: url,
                isDirectory: false,
                size: size.int64Value,
                modificationDate: modDate
            )

            for (lineIdx, line) in lines.enumerated() {
                let nsLine = line as NSString
                let matches = regex.matches(in: line, range: NSRange(location: 0, length: nsLine.length))

                if !matches.isEmpty {
                    let context = contextLines(around: lineIdx, in: lines, count: options.contextLines)
                    let match = SearchMatch(
                        file: entry,
                        lineNumber: lineIdx + 1,
                        lineText: line,
                        context: context
                    )
                    continuation.yield(match)
                }
            }
        } catch {
            logger.debug("error reading file: \(error.localizedDescription)")
        }
    }

    private func isSymlink(_ path: String) -> Bool {
        do {
            let attrs = try fileManager.attributesOfItem(atPath: path)
            return (attrs[.type] as? String) == FileAttributeType.typeSymbolicLink.rawValue
        } catch {
            return false
        }
    }

    private func contextLines(around lineIdx: Int, in lines: [String], count: Int) -> [String] {
        var context: [String] = []
        let start = max(0, lineIdx - count)
        let end = min(lines.count - 1, lineIdx + count)

        for i in start..<lineIdx {
            context.append("  \(i + 1): \(lines[i])")
        }
        for i in (lineIdx + 1)...end {
            context.append("  \(i + 1): \(lines[i])")
        }

        return context
    }
}
