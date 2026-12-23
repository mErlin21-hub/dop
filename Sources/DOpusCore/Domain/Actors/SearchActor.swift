import Foundation
import OSLog
#if os(macOS)
import CoreServices
#endif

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

    // MARK: - Spotlight search

    /// Search using macOS Spotlight (Metadata Query).
    /// Searches by filename and metadata (kind, dates, tags, etc).
    /// Much faster than recursive scanning for indexed volumes.
#if os(macOS)
    package nonisolated func searchSpotlight(
        query: String,
        in scope: URL
    ) -> AsyncThrowingStream<FileEntry, Error> {
        AsyncThrowingStream { continuation in
            let task = Task.detached(priority: .userInitiated) { [weak self] in
                guard let self else {
                    continuation.finish(throwing: CancellationError())
                    return
                }

                // Build MDQuery predicate
                let predicate = self.buildSpotlightPredicate(query: query)
                await self.performSpotlightSearch(
                    predicate: predicate,
                    scope: scope,
                    continuation: continuation
                )

                continuation.finish()
            }
            continuation.onTermination = { _ in
                task.cancel()
            }
        }
    }

    private nonisolated func buildSpotlightPredicate(query: String) -> String {
        // Build predicate for filename and content matching
        // Spotlight predicates: kMDItemFSName, kMDItemContentType, kMDItemTextContent
        let escaped = query.replacingOccurrences(of: "\"", with: "\\\"")
        return "(kMDItemFSName == '\(escaped)'cd || kMDItemTextContent == '\(escaped)'cd)"
    }

    private func performSpotlightSearch(
        predicate: String,
        scope: URL,
        continuation: AsyncThrowingStream<FileEntry, Error>.Continuation
    ) async {
        let session = await MainActor.run {
            SpotlightQuerySession(
                predicate: predicate,
                scope: scope,
                continuation: continuation
            )
        }
        await session.run(timeout: .seconds(5))
    }
#else
    package nonisolated func searchSpotlight(
        query: String,
        in scope: URL
    ) -> AsyncThrowingStream<FileEntry, Error> {
        _ = query
        _ = scope
        return AsyncThrowingStream { continuation in
            continuation.finish()
        }
    }
#endif
}

#if os(macOS)
@MainActor
private final class SpotlightQuerySession: NSObject {
    private let mdQuery = NSMetadataQuery()
    private let continuation: AsyncThrowingStream<FileEntry, Error>.Continuation
    private let notificationCenter = NotificationCenter.default
    private var resumeContinuation: CheckedContinuation<Void, Never>?
    private var isFinished = false

    init(
        predicate: String,
        scope: URL,
        continuation: AsyncThrowingStream<FileEntry, Error>.Continuation
    ) {
        self.continuation = continuation
        super.init()
        mdQuery.predicate = NSPredicate(format: predicate)
        mdQuery.searchScopes = [scope.path]
    }

    func run(timeout: Duration) async {
        await withTaskCancellationHandler {
            await withCheckedContinuation { (checked: CheckedContinuation<Void, Never>) in
                resumeContinuation = checked
                notificationCenter.addObserver(
                    self,
                    selector: #selector(handleUpdate(_:)),
                    name: .NSMetadataQueryDidUpdate,
                    object: mdQuery
                )
                notificationCenter.addObserver(
                    self,
                    selector: #selector(handleFinish(_:)),
                    name: .NSMetadataQueryDidFinishGathering,
                    object: mdQuery
                )
                mdQuery.start()

                Task { @MainActor [weak self] in
                    try? await Task.sleep(for: timeout)
                    self?.finish()
                }
            }
        } onCancel: {
            Task { @MainActor [weak self] in
                self?.finish()
            }
        }
    }

    @objc private func handleUpdate(_ notification: Notification) {
        guard !isFinished else { return }
        emitCurrentResults()
    }

    @objc private func handleFinish(_ notification: Notification) {
        guard !isFinished else { return }
        emitCurrentResults()
        finish()
    }

    private func emitCurrentResults() {
        mdQuery.disableUpdates()
        defer { mdQuery.enableUpdates() }

        let fileManager = FileManager.default
        for i in 0..<mdQuery.resultCount {
            guard let item = mdQuery.result(at: i) as? NSMetadataItem else { continue }
            guard let path = item.value(forAttribute: kMDItemPath as String) as? String else { continue }
            let url = URL(fileURLWithPath: path)
            let size = (item.value(forAttribute: kMDItemFSSize as String) as? NSNumber) ?? 0
            let modDate = (item.value(forAttribute: kMDItemContentModificationDate as String) as? Date) ?? Date()

            var isDir: ObjCBool = false
            fileManager.fileExists(atPath: path, isDirectory: &isDir)

            let fileEntry = FileEntry(
                url: url,
                isDirectory: isDir.boolValue,
                size: size.int64Value,
                modificationDate: modDate
            )
            continuation.yield(fileEntry)
        }
    }

    private func finish() {
        guard !isFinished else { return }
        isFinished = true
        mdQuery.stop()
        notificationCenter.removeObserver(self, name: .NSMetadataQueryDidUpdate, object: mdQuery)
        notificationCenter.removeObserver(self, name: .NSMetadataQueryDidFinishGathering, object: mdQuery)
        let pending = resumeContinuation
        resumeContinuation = nil
        pending?.resume()
    }
}
#endif
