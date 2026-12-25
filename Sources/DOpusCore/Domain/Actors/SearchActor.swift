import Foundation
import OSLog
#if canImport(Darwin)
import Darwin
#endif
#if os(macOS)
import CoreServices
#endif

/// Represents a line match from content search with surrounding context.
package struct SearchMatch: Identifiable, Sendable {
    package let id: UUID
    package let file: FileEntry
    package let lineNumber: Int
    package let lineText: String
    package let context: [String]

    package init(
        id: UUID = UUID(),
        file: FileEntry,
        lineNumber: Int,
        lineText: String,
        context: [String] = []
    ) {
        self.id = id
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

private struct FileIdentity: Hashable {
    let dev: Int32
    let ino: UInt64
}

/// Search actor supporting content-based recursive search and Spotlight queries.
package actor SearchActor {
    /// Skip files larger than 16 MB in recursive content search to prevent OOM.
    package static let maxContentSearchFileBytes: Int64 = 16 * 1024 * 1024
    private static let binaryProbeBytes = 8192

    private nonisolated let logger = Logger(subsystem: "com.rvandlik.dopus", category: "search")

    package init() {}

    /// Search file contents recursively using regex pattern.
    /// Yields SearchMatch objects as they are found during traversal.
    package nonisolated func searchContent(
        pattern: String,
        in directory: URL,
        options: SearchOptions = SearchOptions()
    ) -> AsyncThrowingStream<SearchMatch, Error> {
        AsyncThrowingStream { continuation in
            let task = Task.detached(priority: .userInitiated) { [weak self] in
                do {
                    guard let self else {
                        continuation.finish(throwing: CancellationError())
                        return
                    }

                    let effectivePattern = options.wholeWords ? "\\b(?:\(pattern))\\b" : pattern
                    let regex = try NSRegularExpression(
                        pattern: effectivePattern,
                        options: options.caseSensitive ? [] : [.caseInsensitive]
                    )

                    var visited = Set<FileIdentity>()
                    self.scanDirectory(
                        directory,
                        regex: regex,
                        options: options,
                        visited: &visited,
                        continuation: continuation
                    )

                    continuation.finish()
                } catch is CancellationError {
                    continuation.finish(throwing: CancellationError())
                } catch {
                    continuation.finish(throwing: error)
                }
            }
            continuation.onTermination = { _ in
                task.cancel()
            }
        }
    }

    // MARK: - Nonisolated recursive helpers (keeps I/O off the actor executor)

    private nonisolated func scanDirectory(
        _ url: URL,
        regex: NSRegularExpression,
        options: SearchOptions,
        visited: inout Set<FileIdentity>,
        continuation: AsyncThrowingStream<SearchMatch, Error>.Continuation
    ) {
        guard !Task.isCancelled else { return }

        #if canImport(Darwin)
        if let id = Self.fileIdentity(for: url.path) {
            if !visited.insert(id).inserted {
                return
            }
        }
        #endif

        let fm = FileManager.default
        do {
            let contents = try fm.contentsOfDirectory(at: url, includingPropertiesForKeys: nil)

            for item in contents {
                guard !Task.isCancelled else { return }

                let itemPath = item.path
                let fileName = item.lastPathComponent

                if !options.includeHidden && fileName.hasPrefix(".") {
                    continue
                }

                let itemIsSymlink = Self.isSymlink(itemPath, fm: fm)
                if itemIsSymlink && !options.followSymlinks {
                    continue
                }

                var isDir: ObjCBool = false
                guard fm.fileExists(atPath: itemPath, isDirectory: &isDir) else { continue }

                if isDir.boolValue {
                    scanDirectory(
                        item,
                        regex: regex,
                        options: options,
                        visited: &visited,
                        continuation: continuation
                    )
                } else {
                    scanFile(item, regex: regex, options: options, fm: fm, continuation: continuation)
                }
            }
        } catch {
            logger.debug("error scanning directory: \(error.localizedDescription)")
        }
    }

    private nonisolated func scanFile(
        _ url: URL,
        regex: NSRegularExpression,
        options: SearchOptions,
        fm: FileManager,
        continuation: AsyncThrowingStream<SearchMatch, Error>.Continuation
    ) {
        guard !Task.isCancelled else { return }

        do {
            let attrs = try fm.attributesOfItem(atPath: url.path)
            let fileType = attrs[.type] as? FileAttributeType
            guard fileType == .typeRegular || fileType == .typeSymbolicLink else { return }
            let size = (attrs[.size] as? NSNumber)?.int64Value ?? 0
            guard size <= Self.maxContentSearchFileBytes else { return }

            let handle = try FileHandle(forReadingFrom: url)
            defer { try? handle.close() }
            let probe = try handle.read(upToCount: Self.binaryProbeBytes) ?? Data()
            if probe.contains(0) { return } // Skip binary files
            let rest = try handle.readToEnd() ?? Data()
            var data = Data()
            data.reserveCapacity(probe.count + rest.count)
            data.append(probe)
            data.append(rest)

            guard let content = String(data: data, encoding: .utf8) else { return }
            let lines = content.split(separator: "\n", omittingEmptySubsequences: false).map(String.init)
            let modDate = attrs[.modificationDate] as? Date

            let entry = FileEntry(
                url: url,
                isDirectory: false,
                size: size,
                modificationDate: modDate
            )

            for (lineIdx, line) in lines.enumerated() {
                guard !Task.isCancelled else { return }
                let nsLine = line as NSString
                let matches = regex.matches(in: line, range: NSRange(location: 0, length: nsLine.length))

                if !matches.isEmpty {
                    let context = Self.contextLines(around: lineIdx, in: lines, count: options.contextLines)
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

    private static func isSymlink(_ path: String, fm: FileManager) -> Bool {
        guard let attrs = try? fm.attributesOfItem(atPath: path) else { return false }
        return (attrs[.type] as? String) == FileAttributeType.typeSymbolicLink.rawValue
    }

    #if canImport(Darwin)
    private static func fileIdentity(for path: String) -> FileIdentity? {
        var st = stat()
        guard stat(path, &st) == 0 else { return nil }
        return FileIdentity(dev: st.st_dev, ino: st.st_ino)
    }
    #endif

    private static func contextLines(around lineIdx: Int, in lines: [String], count: Int) -> [String] {
        guard count > 0, !lines.isEmpty else { return [] }
        var context: [String] = []
        let start = max(0, lineIdx - count)
        let end = min(lines.count - 1, lineIdx + count)

        if start < lineIdx {
            for i in start..<lineIdx {
                context.append("  \(i + 1): \(lines[i])")
            }
        }
        if lineIdx + 1 <= end {
            for i in (lineIdx + 1)...end {
                context.append("  \(i + 1): \(lines[i])")
            }
        }

        return context
    }

    // MARK: - Spotlight search

    /// Build a safe, injection-free Spotlight predicate for substring matching.
    package static func makeSpotlightPredicate(query: String) -> NSPredicate {
        let wildcard = "*\(query)*"
        return NSPredicate(
            format: "(kMDItemFSName LIKE[cd] %@) OR (kMDItemTextContent LIKE[cd] %@)",
            wildcard,
            wildcard
        )
    }

#if os(macOS)
    package nonisolated func searchSpotlight(
        query: String,
        in scope: URL
    ) -> AsyncThrowingStream<FileEntry, Error> {
        AsyncThrowingStream { continuation in
            let task = Task.detached(priority: .userInitiated) {
                let session = SpotlightQuerySession(
                    predicate: Self.makeSpotlightPredicate(query: query),
                    scope: scope,
                    continuation: continuation
                )
                await session.run(timeout: .seconds(5))
                continuation.finish()
            }
            continuation.onTermination = { _ in
                task.cancel()
            }
        }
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
/// Runs `NSMetadataQuery` on a dedicated serial `OperationQueue` so Spotlight works
/// identically in both the GUI app and headless CLI/MCP processes (without pumping main CFRunLoop).
private final class SpotlightQuerySession: NSObject, @unchecked Sendable {
    private let mdQuery = NSMetadataQuery()
    private let queue: OperationQueue = {
        let q = OperationQueue()
        q.name = "com.rvandlik.dopus.spotlight"
        q.maxConcurrentOperationCount = 1
        return q
    }()
    private let continuation: AsyncThrowingStream<FileEntry, Error>.Continuation
    private let notificationCenter = NotificationCenter.default
    private let lock = NSLock()
    private var resumeContinuation: CheckedContinuation<Void, Never>?
    private var timeoutTask: Task<Void, Never>?
    private var emittedPaths = Set<String>()
    private var emittedCount = 0
    private var isFinished = false

    init(
        predicate: NSPredicate,
        scope: URL,
        continuation: AsyncThrowingStream<FileEntry, Error>.Continuation
    ) {
        self.continuation = continuation
        super.init()
        mdQuery.predicate = predicate
        mdQuery.searchScopes = [scope.path]
        mdQuery.operationQueue = queue
    }

    func run(timeout: Duration) async {
        await withTaskCancellationHandler {
            await withCheckedContinuation { (checked: CheckedContinuation<Void, Never>) in
                lock.lock()
                if isFinished || Task.isCancelled {
                    isFinished = true
                    lock.unlock()
                    checked.resume()
                    return
                }
                resumeContinuation = checked
                lock.unlock()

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

                queue.addOperation { [weak self] in
                    guard let self else { return }
                    self.lock.lock()
                    let done = self.isFinished
                    self.lock.unlock()
                    if !done {
                        self.mdQuery.start()
                    }
                }

                let task = Task.detached { [weak self] in
                    do {
                        try await Task.sleep(for: timeout)
                    } catch {
                        return
                    }
                    self?.finish()
                }
                lock.lock()
                timeoutTask = task
                lock.unlock()
            }
        } onCancel: { [weak self] in
            self?.finish()
        }
    }

    @objc private func handleUpdate(_ notification: Notification) {
        emitNewResults()
    }

    @objc private func handleFinish(_ notification: Notification) {
        emitNewResults()
        finish()
    }

    private func emitNewResults() {
        lock.lock()
        if isFinished {
            lock.unlock()
            return
        }
        lock.unlock()

        mdQuery.disableUpdates()
        defer { mdQuery.enableUpdates() }

        let total = mdQuery.resultCount
        let start = emittedCount
        guard start < total else { return }
        emittedCount = total

        let fileManager = FileManager.default
        for i in start..<total {
            guard let item = mdQuery.result(at: i) as? NSMetadataItem else { continue }
            guard let path = item.value(forAttribute: kMDItemPath as String) as? String else { continue }
            guard emittedPaths.insert(path).inserted else { continue }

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
        lock.lock()
        guard !isFinished else {
            lock.unlock()
            return
        }
        isFinished = true
        let pending = resumeContinuation
        resumeContinuation = nil
        let timer = timeoutTask
        timeoutTask = nil
        lock.unlock()

        timer?.cancel()
        notificationCenter.removeObserver(self, name: .NSMetadataQueryDidUpdate, object: mdQuery)
        notificationCenter.removeObserver(self, name: .NSMetadataQueryDidFinishGathering, object: mdQuery)
        queue.addOperation { [self] in
            self.mdQuery.stop()
        }
        pending?.resume()
    }
}
#endif
