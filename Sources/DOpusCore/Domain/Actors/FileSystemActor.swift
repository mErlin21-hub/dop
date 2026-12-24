import Foundation

package enum FileCopyError: LocalizedError {
    case destinationNotDirectory(URL)
    case sourceMissing(URL)
    case sameSourceAndDestination(URL)
    case destinationInsideSource(source: URL, destination: URL)
    case overwriteFailed(source: URL, destination: URL, underlying: Error)
    case copyFailed(source: URL, destination: URL, underlying: Error)
    case moveFailed(source: URL, destination: URL, underlying: Error)

    package var errorDescription: String? {
        switch self {
        case .destinationNotDirectory(let url):
            return "Destination is not a folder: \(url.path)"
        case .sourceMissing(let url):
            return "Source file is missing: \(url.path)"
        case .sameSourceAndDestination(let url):
            return "Source and destination are the same path: \(url.path). Choose a different destination folder."
        case .destinationInsideSource(let source, _):
            return "Cannot copy \(source.lastPathComponent) into one of its own subfolders. Choose a destination outside the source."
        case .overwriteFailed(let source, let destination, let underlying):
            return "Failed to overwrite while copying \(source.lastPathComponent) to \(destination.path): \(underlying.localizedDescription)"
        case .copyFailed(let source, let destination, let underlying):
            return "Failed to copy \(source.lastPathComponent) to \(destination.path): \(underlying.localizedDescription)"
        case .moveFailed(let source, let destination, let underlying):
            return "Failed to move \(source.lastPathComponent) to \(destination.path): \(underlying.localizedDescription)"
        }
    }
}

package actor FileSystemActor {
    package init() {}
    private let fileManager = FileManager.default

    package func listDirectory(_ url: URL) async throws -> [FileEntry] {
        let keys: Set<URLResourceKey> = [
            .isDirectoryKey,
            .fileSizeKey,
            .contentModificationDateKey,
            .creationDateKey
        ]
        let urls = try fileManager.contentsOfDirectory(
            at: url,
            includingPropertiesForKeys: Array(keys),
            options: [.skipsPackageDescendants, .skipsHiddenFiles]
        )

        var entries: [FileEntry] = []
        entries.reserveCapacity(urls.count)

        for fileURL in urls {
            let values = try fileURL.resourceValues(forKeys: keys)
            var st = stat()
            let perms: Int? = lstat(fileURL.path, &st) == 0 ? Int(st.st_mode & 0o777) : nil
            entries.append(
                FileEntry(
                    url: fileURL,
                    isDirectory: values.isDirectory ?? false,
                    size: Int64(values.fileSize ?? 0),
                    modificationDate: values.contentModificationDate,
                    creationDate: values.creationDate,
                    posixPermissions: perms
                )
            )
        }

        return entries.sorted { lhs, rhs in
            if lhs.isDirectory != rhs.isDirectory {
                return lhs.isDirectory && !rhs.isDirectory
            }
            return lhs.name.localizedCaseInsensitiveCompare(rhs.name) == .orderedAscending
        }
    }

    package func conflicts(_ sources: [URL], in destination: URL) -> [URL] {
        sources.filter { source in
            let destinationURL = destination.appendingPathComponent(source.lastPathComponent)
            return fileManager.fileExists(atPath: destinationURL.path)
        }
    }

    package func copyItems(_ sources: [URL], to destination: URL, policy: ConflictPolicy = .overwrite) -> AsyncThrowingStream<CopyProgress, Error> {
        transferItems(sources, to: destination, mode: .copy, policy: policy)
    }

    package func moveItems(_ sources: [URL], to destination: URL, policy: ConflictPolicy = .overwrite) -> AsyncThrowingStream<CopyProgress, Error> {
        transferItems(sources, to: destination, mode: .move, policy: policy)
    }

    package func rename(_ url: URL, to newName: String) throws -> URL {
        let destination = url.deletingLastPathComponent().appendingPathComponent(newName)
        try fileManager.moveItem(at: url, to: destination)
        return destination
    }

    package func duplicate(_ url: URL) throws -> URL {
        let ext = url.pathExtension
        let baseName = ext.isEmpty
            ? url.lastPathComponent
            : String(url.lastPathComponent.dropLast(ext.count + 1))
        let directory = url.deletingLastPathComponent()

        var attempt = 0
        var candidate: URL
        repeat {
            let suffix = attempt == 0 ? " copy" : " copy \(attempt)"
            let fileName = ext.isEmpty ? baseName + suffix : baseName + suffix + "." + ext
            candidate = directory.appendingPathComponent(fileName)
            attempt += 1
        } while fileManager.fileExists(atPath: candidate.path)

        try fileManager.copyItem(at: url, to: candidate)
        return candidate
    }

    package func moveToTrash(_ url: URL) throws {
        _ = try fileManager.trashItem(at: url, resultingItemURL: nil)
    }

    package func deletePermanently(_ url: URL) throws {
        try fileManager.removeItem(at: url)
    }

    package func createDirectory(at url: URL) throws {
        try fileManager.createDirectory(at: url, withIntermediateDirectories: false, attributes: nil)
    }

    /// Returns path strings for tab-completion of `text`. Directories get a trailing "/".
    package func pathCompletions(for text: String) -> [String] {
        guard text.hasPrefix("/") else { return [] }

        let parentPath: String
        let prefix: String
        if text.hasSuffix("/") {
            parentPath = text
            prefix = ""
        } else {
            let url = URL(fileURLWithPath: text)
            parentPath = url.deletingLastPathComponent().path
            prefix = url.lastPathComponent
        }
        // Listing the root without a prefix would be too noisy
        if parentPath == "/" && prefix.isEmpty { return [] }

        let parentURL = URL(fileURLWithPath: parentPath)
        guard let children = try? fileManager.contentsOfDirectory(
            at: parentURL,
            includingPropertiesForKeys: [.isDirectoryKey],
            options: []
        ) else { return [] }

        return children
            .filter { prefix.isEmpty || $0.lastPathComponent.lowercased().hasPrefix(prefix.lowercased()) }
            .compactMap { item -> String? in
                let isDir = (try? item.resourceValues(forKeys: [.isDirectoryKey]))?.isDirectory ?? false
                return item.path + (isDir ? "/" : "")
            }
            .sorted()
    }

    private func transferItems(_ sources: [URL], to destination: URL, mode: TransferMode, policy: ConflictPolicy) -> AsyncThrowingStream<CopyProgress, Error> {
        AsyncThrowingStream { continuation in
            Task {
                do {
                    await DebugEventLogger.shared.log(
                        category: "filesystem",
                        action: "\(mode.rawValue)-request",
                        payload: [
                            "count": String(sources.count),
                            "destination": destination.path,
                            "policy": policy.rawValue
                        ]
                    )

                    var isDirectory: ObjCBool = false
                    guard fileManager.fileExists(atPath: destination.path, isDirectory: &isDirectory), isDirectory.boolValue else {
                        throw FileCopyError.destinationNotDirectory(destination)
                    }

                    // Pre-flight: reject if destination is inside any source directory
                    let dstPath = destination.standardizedFileURL.path
                    for source in sources {
                        let srcPath = source.standardizedFileURL.path
                        if dstPath == srcPath || dstPath.hasPrefix(srcPath + "/") {
                            throw FileCopyError.destinationInsideSource(source: source, destination: destination)
                        }
                    }

                    let total = sources.count
                    var completed = 0

                    for source in sources {
                        try Task.checkCancellation()

                        guard fileManager.fileExists(atPath: source.path) else {
                            throw FileCopyError.sourceMissing(source)
                        }

                        var destinationURL = destination.appendingPathComponent(source.lastPathComponent)
                        if source.standardizedFileURL.path == destinationURL.standardizedFileURL.path {
                            throw FileCopyError.sameSourceAndDestination(source)
                        }

                        if fileManager.fileExists(atPath: destinationURL.path) {
                            switch policy {
                            case .ask:
                                throw FileCopyError.copyFailed(source: source, destination: destinationURL, underlying: NSError(domain: "DOpus", code: 1, userInfo: [NSLocalizedDescriptionKey: "Conflict policy Ask must be resolved by UI before transfer starts."]))
                            case .skip:
                                completed += 1
                                continuation.yield(
                                    CopyProgress(
                                        completedItems: completed,
                                        totalItems: total,
                                        currentName: source.lastPathComponent,
                                        mode: mode,
                                        action: "skipped"
                                    )
                                )
                                continue
                            case .rename:
                                destinationURL = uniqueDestinationURL(for: destinationURL)
                            case .overwrite:
                                do {
                                    try fileManager.removeItem(at: destinationURL)
                                } catch {
                                    throw FileCopyError.overwriteFailed(source: source, destination: destinationURL, underlying: error)
                                }
                            }
                        }

                        switch mode {
                        case .copy:
                            do {
                                try fileManager.copyItem(at: source, to: destinationURL)
                            } catch {
                                throw FileCopyError.copyFailed(source: source, destination: destinationURL, underlying: error)
                            }
                        case .move:
                            do {
                                try fileManager.moveItem(at: source, to: destinationURL)
                            } catch {
                                throw FileCopyError.moveFailed(source: source, destination: destinationURL, underlying: error)
                            }
                        }

                        completed += 1
                        continuation.yield(
                            CopyProgress(
                                completedItems: completed,
                                totalItems: total,
                                currentName: source.lastPathComponent,
                                mode: mode,
                                action: mode == .copy ? "copied" : "moved"
                            )
                        )
                    }

                    continuation.finish()
                } catch is CancellationError {
                    continuation.finish(throwing: CancellationError())
                } catch {
                    continuation.finish(throwing: error)
                }
            }
        }
    }

    private func uniqueDestinationURL(for original: URL) -> URL {
        let ext = original.pathExtension
        let baseName = ext.isEmpty ? original.lastPathComponent : String(original.lastPathComponent.dropLast(ext.count + 1))
        let directory = original.deletingLastPathComponent()

        var attempt = 1
        var candidate = original
        while fileManager.fileExists(atPath: candidate.path) {
            let suffix = " (\(attempt))"
            let fileName = ext.isEmpty ? baseName + suffix : baseName + suffix + "." + ext
            candidate = directory.appendingPathComponent(fileName)
            attempt += 1
        }
        return candidate
    }
}
