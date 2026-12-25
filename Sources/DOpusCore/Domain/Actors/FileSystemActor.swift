import Foundation
#if canImport(Darwin)
import Darwin
#endif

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

    package func listDirectory(_ url: URL, includeHidden: Bool = false) async throws -> [FileEntry] {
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

        let urls = try fileManager.contentsOfDirectory(
            at: url,
            includingPropertiesForKeys: Array(keys),
            options: options
        )

        var entries: [FileEntry] = []
        entries.reserveCapacity(urls.count)

        for fileURL in urls {
            guard let values = try? fileURL.resourceValues(forKeys: keys) else { continue }
            var st = stat()
            let perms: Int? = lstat(fileURL.path, &st) == 0 ? Int(st.st_mode & 0o777) : nil
            var isDir = values.isDirectory ?? false
            if values.isSymbolicLink == true {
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
            entries.append(
                FileEntry(
                    url: fileURL,
                    isDirectory: isDir,
                    size: Int64(values.fileSize ?? 0),
                    modificationDate: values.contentModificationDate,
                    contentType: values.contentType ?? (isDir ? .folder : .data),
                    creationDate: values.creationDate,
                    posixPermissions: perms,
                    tags: tags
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

    package struct RecursiveListResult: Sendable {
        package let entries: [FileEntry]
        package let truncated: Bool
    }

    /// Recursively enumerates regular files (skipping directories & packages) under `directory`
    /// for Branch View (`⌘⇧B`). Runs off the actor executor and honors task cancellation.
    package nonisolated func listFilesRecursively(
        in directory: URL,
        includeHidden: Bool = false,
        maxItems: Int = 5000
    ) async throws -> RecursiveListResult {
        try await Task.detached(priority: .userInitiated) {
            try Self.enumerateFilesSync(in: directory, includeHidden: includeHidden, maxItems: maxItems)
        }.value
    }

    private static func enumerateFilesSync(
        in directory: URL,
        includeHidden: Bool,
        maxItems: Int
    ) throws -> RecursiveListResult {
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

        var options: FileManager.DirectoryEnumerationOptions = [.skipsPackageDescendants]
        if !includeHidden {
            options.insert(.skipsHiddenFiles)
        }

        guard let enumerator = fm.enumerator(
            at: directory,
            includingPropertiesForKeys: Array(keys),
            options: options,
            errorHandler: { _, _ in true }
        ) else {
            return RecursiveListResult(entries: [], truncated: false)
        }

        var results: [FileEntry] = []
        results.reserveCapacity(min(256, maxItems))
        var truncated = false
        var seen = 0

        for case let fileURL as URL in enumerator {
            seen &+= 1
            if seen % 128 == 0 && Task.isCancelled {
                throw CancellationError()
            }
            guard let values = try? fileURL.resourceValues(forKeys: keys) else { continue }
            var isDir = values.isDirectory ?? false
            if values.isSymbolicLink == true {
                var targetStat = stat()
                if stat(fileURL.path, &targetStat) == 0 && (targetStat.st_mode & S_IFMT) == S_IFDIR {
                    isDir = true
                }
            }
            if isDir { continue }

            if results.count >= maxItems {
                truncated = true
                break
            }

            var st = stat()
            let perms: Int? = lstat(fileURL.path, &st) == 0 ? Int(st.st_mode & 0o777) : nil
            #if os(macOS)
            let tags = values.tagNames ?? []
            #else
            let tags: [String] = []
            #endif

            results.append(
                FileEntry(
                    url: fileURL,
                    isDirectory: false,
                    size: Int64(values.fileSize ?? 0),
                    modificationDate: values.contentModificationDate,
                    contentType: values.contentType ?? .data,
                    creationDate: values.creationDate,
                    posixPermissions: perms,
                    tags: tags
                )
            )
        }

        try Task.checkCancellation()
        return RecursiveListResult(entries: results, truncated: truncated)
    }

    package func conflicts(_ sources: [URL], in destination: URL) -> [URL] {
        sources.filter { source in
            let destinationURL = destination.appendingPathComponent(source.lastPathComponent)
            return Self.entryExists(at: destinationURL)
        }
    }

    package func copyItems(_ sources: [URL], to destination: URL, policy: ConflictPolicy = .overwrite) -> AsyncThrowingStream<CopyProgress, Error> {
        transferItems(sources, to: destination, mode: .copy, policy: policy)
    }

    package func moveItems(_ sources: [URL], to destination: URL, policy: ConflictPolicy = .overwrite) -> AsyncThrowingStream<CopyProgress, Error> {
        transferItems(sources, to: destination, mode: .move, policy: policy)
    }

    package func rename(_ url: URL, to newName: String) throws -> URL {
        let trimmed = newName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, trimmed != ".", trimmed != "..", !trimmed.contains("/"), !trimmed.contains(":") else {
            throw NSError(
                domain: "DOpus",
                code: 2,
                userInfo: [NSLocalizedDescriptionKey: "Invalid file name: \(newName)"]
            )
        }
        let destination = url.deletingLastPathComponent().appendingPathComponent(trimmed)
        try fileManager.moveItem(at: url, to: destination)
        return destination
    }

    package func duplicate(_ url: URL) throws -> URL {
        let isDir = Self.isDirectory(at: url)
        let ext = isDir ? "" : url.pathExtension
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
        } while Self.entryExists(at: candidate)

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

    /// Replace Finder tags on a file or folder (macOS only).
    package func setTags(_ tags: [String], on url: URL) throws {
        #if os(macOS)
        try (url as NSURL).setResourceValue(tags, forKey: .tagNamesKey)
        #else
        throw NSError(
            domain: "DOpus",
            code: 3,
            userInfo: [NSLocalizedDescriptionKey: "Finder tags are only supported on macOS."]
        )
        #endif
    }

    /// Returns path strings for tab-completion of `text`. Directories get a trailing "/".
    package func pathCompletions(for text: String) -> [String] {
        let expanded: String
        if text.hasPrefix("~") {
            expanded = (text as NSString).expandingTildeInPath
        } else {
            expanded = text
        }
        guard expanded.hasPrefix("/") else { return [] }

        let parentPath: String
        let prefix: String
        if expanded.hasSuffix("/") {
            parentPath = expanded
            prefix = ""
        } else {
            let url = URL(fileURLWithPath: expanded)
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

    // MARK: - Canonical path & existence helpers

    private static func canonicalPath(_ url: URL) -> String {
        url.resolvingSymlinksInPath().standardizedFileURL.path
    }

    private static func sameFileSystemItem(_ a: URL, _ b: URL) -> Bool {
        if let idA = (try? a.resourceValues(forKeys: [.fileResourceIdentifierKey]))?.fileResourceIdentifier as? NSObject,
           let idB = (try? b.resourceValues(forKeys: [.fileResourceIdentifierKey]))?.fileResourceIdentifier as? NSObject {
            return idA.isEqual(idB)
        }
        return canonicalPath(a) == canonicalPath(b)
    }

    private static func entryExists(at url: URL) -> Bool {
        var st = stat()
        return lstat(url.path, &st) == 0
    }

    private static func isDirectory(at url: URL) -> Bool {
        var st = stat()
        guard lstat(url.path, &st) == 0 else { return false }
        return (st.st_mode & S_IFMT) == S_IFDIR
    }

    private static func isSymlink(at url: URL) -> Bool {
        var st = stat()
        guard lstat(url.path, &st) == 0 else { return false }
        return (st.st_mode & S_IFMT) == S_IFLNK
    }

    private static func fileSize(at url: URL) -> Int64 {
        var st = stat()
        guard lstat(url.path, &st) == 0 else { return 0 }
        guard (st.st_mode & S_IFMT) == S_IFREG else { return 0 }
        return Int64(st.st_size)
    }

    private static func measureItem(_ url: URL, fm: FileManager) -> (files: Int, bytes: Int64) {
        if isSymlink(at: url) {
            return (1, 0)
        }
        if !isDirectory(at: url) {
            return (1, fileSize(at: url))
        }
        var totalFiles = 0
        var totalBytes: Int64 = 0
        let keys: [URLResourceKey] = [.isDirectoryKey, .isSymbolicLinkKey, .fileSizeKey]
        if let enumerator = fm.enumerator(at: url, includingPropertiesForKeys: keys, options: []) {
            for case let child as URL in enumerator {
                let vals = try? child.resourceValues(forKeys: Set(keys))
                if vals?.isSymbolicLink == true {
                    totalFiles += 1
                } else if vals?.isDirectory == true {
                    continue
                } else {
                    totalFiles += 1
                    totalBytes += Int64(vals?.fileSize ?? 0)
                }
            }
        }
        return (max(1, totalFiles), totalBytes)
    }

    // MARK: - Streaming transfer engine

    private func transferItems(_ sources: [URL], to destination: URL, mode: TransferMode, policy: ConflictPolicy) -> AsyncThrowingStream<CopyProgress, Error> {
        AsyncThrowingStream { continuation in
            let task = Task.detached(priority: .userInitiated) {
                let fm = FileManager.default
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

                    var isDirObjC: ObjCBool = false
                    guard fm.fileExists(atPath: destination.path, isDirectory: &isDirObjC), isDirObjC.boolValue else {
                        throw FileCopyError.destinationNotDirectory(destination)
                    }

                    // Pre-flight: reject if destination is inside any real source directory (skip symlinks).
                    let dstCanonical = Self.canonicalPath(destination)
                    for source in sources {
                        guard !Self.isSymlink(at: source), Self.isDirectory(at: source) else { continue }
                        let srcCanonical = Self.canonicalPath(source)
                        if srcCanonical == "/" || dstCanonical == srcCanonical || dstCanonical.hasPrefix(srcCanonical + "/") {
                            throw FileCopyError.destinationInsideSource(source: source, destination: destination)
                        }
                    }

                    // Pre-flight: calculate total files and bytes for accurate progress.
                    var totalUnits = 0
                    var totalBytes: Int64 = 0
                    var itemSizes: [URL: (files: Int, bytes: Int64)] = [:]
                    for source in sources {
                        try Task.checkCancellation()
                        guard Self.entryExists(at: source) else {
                            throw FileCopyError.sourceMissing(source)
                        }
                        let measured = Self.measureItem(source, fm: fm)
                        itemSizes[source] = measured
                        totalUnits += measured.files
                        totalBytes += measured.bytes
                    }
                    totalUnits = max(sources.count, totalUnits)

                    var completedUnits = 0
                    var completedBytes: Int64 = 0
                    var lastEmittedBytes: Int64 = 0
                    let byteStepThreshold = max(Int64(1), totalBytes / 20) // emit at least every 5%
                    var lastEmit = ContinuousClock.Instant.now.advanced(by: .milliseconds(-100))

                    let emitProgress: (String, String, Bool) -> Void = { name, action, force in
                        let now = ContinuousClock.Instant.now
                        let elapsedEnough = now >= lastEmit.advanced(by: .milliseconds(30))
                        let advancedEnough = totalBytes > 0 && (completedBytes - lastEmittedBytes) >= byteStepThreshold
                        if !force && !elapsedEnough && !advancedEnough {
                            return
                        }
                        lastEmit = now
                        lastEmittedBytes = completedBytes
                        continuation.yield(
                            CopyProgress(
                                completedItems: min(completedUnits, totalUnits),
                                totalItems: totalUnits,
                                currentName: name,
                                mode: mode,
                                action: action,
                                completedBytes: min(completedBytes, totalBytes),
                                totalBytes: totalBytes
                            )
                        )
                    }

                    emitProgress(
                        sources.first?.lastPathComponent ?? "",
                        mode == .copy ? "copying" : "moving",
                        true
                    )

                    for source in sources {
                        try Task.checkCancellation()

                        guard Self.entryExists(at: source) else {
                            throw FileCopyError.sourceMissing(source)
                        }

                        var destinationURL = destination.appendingPathComponent(source.lastPathComponent)
                        if Self.sameFileSystemItem(source, destinationURL) {
                            throw FileCopyError.sameSourceAndDestination(source)
                        }

                        let measured = itemSizes[source] ?? (1, 0)
                        var shouldOverwriteExisting = false

                        if Self.entryExists(at: destinationURL) {
                            switch policy {
                            case .ask:
                                throw FileCopyError.copyFailed(
                                    source: source,
                                    destination: destinationURL,
                                    underlying: NSError(
                                        domain: "DOpus",
                                        code: 1,
                                        userInfo: [NSLocalizedDescriptionKey: "Conflict policy Ask must be resolved by UI before transfer starts."]
                                    )
                                )
                            case .skip:
                                completedUnits += measured.files
                                completedBytes += measured.bytes
                                emitProgress(source.lastPathComponent, "skipped", true)
                                continue
                            case .rename:
                                destinationURL = Self.uniqueDestinationURL(for: destinationURL)
                            case .overwrite:
                                shouldOverwriteExisting = true
                            }
                        }

                        switch mode {
                        case .copy:
                            let tempURL = destination.appendingPathComponent(".dopus-tmp-\(UUID().uuidString)")
                            defer {
                                if Self.entryExists(at: tempURL) {
                                    try? fm.removeItem(at: tempURL)
                                }
                            }
                            do {
                                try Self.copyItemStreaming(
                                    from: source,
                                    to: tempURL,
                                    fm: fm,
                                    onBytesCopied: { bytes in
                                        completedBytes += bytes
                                        emitProgress(source.lastPathComponent, "copying", false)
                                    },
                                    onFileFinished: { name in
                                        completedUnits += 1
                                        emitProgress(name, "copying", true)
                                    }
                                )
                                try Self.commitStagedItem(
                                    stagedURL: tempURL,
                                    to: destinationURL,
                                    overwrite: shouldOverwriteExisting,
                                    source: source,
                                    fm: fm
                                )
                            } catch is CancellationError {
                                throw CancellationError()
                            } catch let copyError as FileCopyError {
                                throw copyError
                            } catch {
                                throw FileCopyError.copyFailed(source: source, destination: destinationURL, underlying: error)
                            }

                        case .move:
                            do {
                                if shouldOverwriteExisting {
                                    let movedDirectly = try Self.trySameVolumeMoveOverwrite(
                                        from: source,
                                        to: destinationURL,
                                        fm: fm
                                    )
                                    if movedDirectly {
                                        completedUnits += measured.files
                                        completedBytes += measured.bytes
                                    } else {
                                        try Self.crossVolumeMove(
                                            from: source,
                                            to: destinationURL,
                                            overwrite: true,
                                            destinationDir: destination,
                                            fm: fm,
                                            onBytesCopied: { bytes in
                                                completedBytes += bytes
                                                emitProgress(source.lastPathComponent, "moving", false)
                                            },
                                            onFileFinished: { name in
                                                completedUnits += 1
                                                emitProgress(name, "moving", true)
                                            }
                                        )
                                    }
                                } else {
                                    // Use POSIX rename(2) directly so cross-volume moves reliably return EXDEV
                                    // instead of FileManager.moveItem blocking synchronously with no progress.
                                    if Darwin.rename(source.path, destinationURL.path) == 0 {
                                        completedUnits += measured.files
                                        completedBytes += measured.bytes
                                    } else if errno == EXDEV {
                                        try Self.crossVolumeMove(
                                            from: source,
                                            to: destinationURL,
                                            overwrite: false,
                                            destinationDir: destination,
                                            fm: fm,
                                            onBytesCopied: { bytes in
                                                completedBytes += bytes
                                                emitProgress(source.lastPathComponent, "moving", false)
                                            },
                                            onFileFinished: { name in
                                                completedUnits += 1
                                                emitProgress(name, "moving", true)
                                            }
                                        )
                                    } else {
                                        throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO)
                                    }
                                }
                            } catch is CancellationError {
                                throw CancellationError()
                            } catch let copyError as FileCopyError {
                                throw copyError
                            } catch {
                                throw FileCopyError.moveFailed(source: source, destination: destinationURL, underlying: error)
                            }
                        }

                        emitProgress(source.lastPathComponent, mode == .copy ? "copied" : "moved", true)
                    }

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

    private static func copyItemStreaming(
        from source: URL,
        to destination: URL,
        fm: FileManager,
        onBytesCopied: (Int64) -> Void,
        onFileFinished: (String) -> Void
    ) throws {
        try Task.checkCancellation()

        if isSymlink(at: source) {
            let target = try fm.destinationOfSymbolicLink(atPath: source.path)
            try fm.createSymbolicLink(atPath: destination.path, withDestinationPath: target)
            onFileFinished(source.lastPathComponent)
            return
        }

        if isDirectory(at: source) {
            try fm.createDirectory(at: destination, withIntermediateDirectories: false, attributes: nil)
            let children = try fm.contentsOfDirectory(at: source, includingPropertiesForKeys: nil, options: [])
            for child in children {
                let childDst = destination.appendingPathComponent(child.lastPathComponent)
                try copyItemStreaming(
                    from: child,
                    to: childDst,
                    fm: fm,
                    onBytesCopied: onBytesCopied,
                    onFileFinished: onFileFinished
                )
            }
            #if os(macOS)
            copyfile(source.path, destination.path, nil, copyfile_flags_t(COPYFILE_METADATA))
            #endif
            return
        }

        try copyFileChunked(from: source, to: destination, onBytesCopied: onBytesCopied)
        onFileFinished(source.lastPathComponent)
    }

    private static func copyFileChunked(
        from source: URL,
        to destination: URL,
        onBytesCopied: (Int64) -> Void
    ) throws {
        var st = stat()
        guard lstat(source.path, &st) == 0 else {
            throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .ENOENT)
        }
        guard (st.st_mode & S_IFMT) == S_IFREG else {
            throw NSError(
                domain: "DOpus",
                code: 4,
                userInfo: [NSLocalizedDescriptionKey: "Cannot copy special file (FIFO/socket/device): \(source.lastPathComponent)"]
            )
        }

        let srcFD = Darwin.open(source.path, O_RDONLY | O_NONBLOCK)
        guard srcFD >= 0 else {
            throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO)
        }
        defer { Darwin.close(srcFD) }
        // Clear O_NONBLOCK after opening regular file.
        let flags = fcntl(srcFD, F_GETFL)
        if flags >= 0 { _ = fcntl(srcFD, F_SETFL, flags & ~O_NONBLOCK) }

        let dstFD = Darwin.open(destination.path, O_WRONLY | O_CREAT | O_TRUNC, 0o644)
        guard dstFD >= 0 else {
            throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO)
        }
        var dstOpen = true
        defer {
            if dstOpen { Darwin.close(dstFD) }
        }

        let chunkSize = 1024 * 1024 // 1 MB
        let buffer = UnsafeMutableRawPointer.allocate(byteCount: chunkSize, alignment: 4096)
        defer { buffer.deallocate() }

        while true {
            try Task.checkCancellation()
            let bytesRead = Darwin.read(srcFD, buffer, chunkSize)
            if bytesRead == 0 {
                break
            }
            if bytesRead < 0 {
                if errno == EINTR { continue }
                throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO)
            }

            var writtenTotal = 0
            while writtenTotal < bytesRead {
                let written = Darwin.write(dstFD, buffer.advanced(by: writtenTotal), bytesRead - writtenTotal)
                if written < 0 {
                    if errno == EINTR { continue }
                    throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO)
                }
                writtenTotal += written
            }
            onBytesCopied(Int64(bytesRead))
        }

        Darwin.close(dstFD)
        dstOpen = false

        #if os(macOS)
        copyfile(source.path, destination.path, nil, copyfile_flags_t(COPYFILE_METADATA))
        #endif
    }

    private static func commitStagedItem(
        stagedURL: URL,
        to destinationURL: URL,
        overwrite: Bool,
        source: URL,
        fm: FileManager
    ) throws {
        if !overwrite || !entryExists(at: destinationURL) {
            try fm.moveItem(at: stagedURL, to: destinationURL)
            return
        }

        // Atomic swap: back up existing destination, move staged into place, then delete backup.
        if !isDirectory(at: destinationURL) && !isDirectory(at: stagedURL) && !isSymlink(at: destinationURL) {
            do {
                _ = try fm.replaceItemAt(destinationURL, withItemAt: stagedURL)
                return
            } catch {
                // Fall through to backup-rename swap below.
            }
        }

        let backupURL = destinationURL.deletingLastPathComponent()
            .appendingPathComponent(".dopus-bak-\(UUID().uuidString)")
        do {
            try fm.moveItem(at: destinationURL, to: backupURL)
        } catch {
            throw FileCopyError.overwriteFailed(source: source, destination: destinationURL, underlying: error)
        }

        do {
            try fm.moveItem(at: stagedURL, to: destinationURL)
            try? fm.removeItem(at: backupURL)
        } catch {
            // Roll back original destination on failure.
            try? fm.moveItem(at: backupURL, to: destinationURL)
            throw FileCopyError.overwriteFailed(source: source, destination: destinationURL, underlying: error)
        }
    }

    private static func trySameVolumeMoveOverwrite(
        from source: URL,
        to destinationURL: URL,
        fm: FileManager
    ) throws -> Bool {
        let backupURL = destinationURL.deletingLastPathComponent()
            .appendingPathComponent(".dopus-bak-\(UUID().uuidString)")
        guard Darwin.rename(destinationURL.path, backupURL.path) == 0 else {
            if errno == EXDEV { return false }
            throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO)
        }

        if Darwin.rename(source.path, destinationURL.path) == 0 {
            try? fm.removeItem(at: backupURL)
            return true
        }
        let moveErrno = errno
        _ = Darwin.rename(backupURL.path, destinationURL.path)
        if moveErrno == EXDEV {
            return false
        }
        throw POSIXError(POSIXErrorCode(rawValue: moveErrno) ?? .EIO)
    }

    private static func crossVolumeMove(
        from source: URL,
        to destinationURL: URL,
        overwrite: Bool,
        destinationDir: URL,
        fm: FileManager,
        onBytesCopied: (Int64) -> Void,
        onFileFinished: (String) -> Void
    ) throws {
        let tempURL = destinationDir.appendingPathComponent(".dopus-tmp-\(UUID().uuidString)")
        defer {
            if entryExists(at: tempURL) {
                try? fm.removeItem(at: tempURL)
            }
        }
        try copyItemStreaming(
            from: source,
            to: tempURL,
            fm: fm,
            onBytesCopied: onBytesCopied,
            onFileFinished: onFileFinished
        )
        try commitStagedItem(
            stagedURL: tempURL,
            to: destinationURL,
            overwrite: overwrite,
            source: source,
            fm: fm
        )
        try fm.removeItem(at: source)
    }

    private static func uniqueDestinationURL(for original: URL) -> URL {
        let isDir = isDirectory(at: original)
        let ext = isDir ? "" : original.pathExtension
        let baseName = ext.isEmpty ? original.lastPathComponent : String(original.lastPathComponent.dropLast(ext.count + 1))
        let directory = original.deletingLastPathComponent()

        var attempt = 1
        var candidate = original
        while entryExists(at: candidate) {
            let suffix = " (\(attempt))"
            let fileName = ext.isEmpty ? baseName + suffix : baseName + suffix + "." + ext
            candidate = directory.appendingPathComponent(fileName)
            attempt += 1
        }
        return candidate
    }
}
