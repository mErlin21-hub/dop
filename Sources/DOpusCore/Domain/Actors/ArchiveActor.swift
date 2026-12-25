import Foundation
import OSLog
import ZIPFoundation

/// Represents an entry (file or directory) within an archive.
package struct ArchiveEntry: Identifiable, Sendable {
    package let id: String  // path within archive
    package let name: String
    package let size: Int64
    package let compressedSize: Int64
    package let modificationDate: Date
    package let isDirectory: Bool

    package init(
        path: String,
        name: String,
        size: Int64,
        compressedSize: Int64,
        modificationDate: Date,
        isDirectory: Bool
    ) {
        self.id = path
        self.name = name
        self.size = size
        self.compressedSize = compressedSize
        self.modificationDate = modificationDate
        self.isDirectory = isDirectory
    }
}

/// Supported archive formats.
package enum ArchiveFormat: String, Sendable {
    case zip
    case tar
    case tarGz = "tar.gz"
    case tarBz2 = "tar.bz2"
    case tarXz = "tar.xz"
    case sevenZ = "7z"
}

/// Archive error types.
package enum ArchiveError: LocalizedError, Sendable {
    case corruptArchive
    case cannotCreateArchive
    case unsupportedFormat(String)
    case extractionFailed(String)

    package var errorDescription: String? {
        switch self {
        case .corruptArchive:
            return "The archive file is corrupted or cannot be read."
        case .cannotCreateArchive:
            return "Failed to create archive."
        case .unsupportedFormat(let format):
            return "Archive format '\(format)' is not supported yet."
        case .extractionFailed(let msg):
            return "Extraction failed: \(msg)"
        }
    }
}

/// Archive actor for listing, extracting, and creating archives.
/// Uses ZIPFoundation for `.zip` on all platforms, and system `tar` / `7z` on macOS.
package actor ArchiveActor {

    private let logger = Logger(subsystem: "com.rvandlik.dopus", category: "archive")
    private let fileManager = FileManager.default

    package init() {}

    /// Detect archive format from URL filename (handles compound `.tar.*` extensions).
    package static func detectFormat(for archiveURL: URL) -> ArchiveFormat? {
        let lowerName = archiveURL.lastPathComponent.lowercased()
        if lowerName.hasSuffix(".tar.gz") || lowerName.hasSuffix(".tgz") {
            return .tarGz
        }
        if lowerName.hasSuffix(".tar.bz2") || lowerName.hasSuffix(".tbz2") || lowerName.hasSuffix(".tbz") {
            return .tarBz2
        }
        if lowerName.hasSuffix(".tar.xz") || lowerName.hasSuffix(".txz") {
            return .tarXz
        }
        switch archiveURL.pathExtension.lowercased() {
        case "zip": return .zip
        case "tar": return .tar
        case "7z":  return .sevenZ
        default:    return nil
        }
    }

    /// List entries in an archive without extracting.
    package func list(_ archiveURL: URL) async throws -> [ArchiveEntry] {
        logger.debug("listing archive: \(archiveURL.path)")

        guard let format = Self.detectFormat(for: archiveURL) else {
            throw ArchiveError.unsupportedFormat(archiveURL.pathExtension.lowercased())
        }

        switch format {
        case .zip:
            return try listZipArchive(archiveURL)
        #if os(macOS)
        case .tar:
            return try await listTarArchive(archiveURL, flag: "-tf")
        case .tarGz:
            return try await listTarArchive(archiveURL, flag: "-tzf")
        case .tarBz2:
            return try await listTarArchive(archiveURL, flag: "-tjf")
        case .tarXz:
            return try await listTarArchive(archiveURL, flag: "-tJf")
        case .sevenZ:
            return try await list7zArchive(archiveURL)
        #else
        default:
            throw ArchiveError.unsupportedFormat(format.rawValue)
        #endif
        }
    }

    /// Extract specific entries (or all entries if `entries` is empty) from archive to destination.
    package func extract(
        _ entries: [ArchiveEntry],
        from archiveURL: URL,
        to destination: URL,
        password: String? = nil
    ) async throws {
        logger.debug("extracting \(entries.count) entries from \(archiveURL.path)")

        guard let format = Self.detectFormat(for: archiveURL) else {
            throw ArchiveError.unsupportedFormat(archiveURL.pathExtension.lowercased())
        }

        try fileManager.createDirectory(at: destination, withIntermediateDirectories: true)

        switch format {
        case .zip:
            try extractZipArchive(from: archiveURL, to: destination, entries: entries)
        #if os(macOS)
        case .tar:
            try await extractTarArchive(from: archiveURL, to: destination, flag: "-xf", entries: entries)
        case .tarGz:
            try await extractTarArchive(from: archiveURL, to: destination, flag: "-xzf", entries: entries)
        case .tarBz2:
            try await extractTarArchive(from: archiveURL, to: destination, flag: "-xjf", entries: entries)
        case .tarXz:
            try await extractTarArchive(from: archiveURL, to: destination, flag: "-xJf", entries: entries)
        case .sevenZ:
            try await extract7zArchive(from: archiveURL, to: destination, entries: entries, password: password)
        #else
        default:
            _ = password
            throw ArchiveError.unsupportedFormat(format.rawValue)
        #endif
        }
    }

    /// Create a new archive with specified format.
    package func create(
        at destinationURL: URL,
        format: ArchiveFormat,
        from sources: [URL]
    ) async throws {
        logger.debug("creating \(format.rawValue) archive: \(destinationURL.path)")

        switch format {
        case .zip:
            try createZipArchive(at: destinationURL, from: sources)
        default:
            logger.warning("archive creation not yet supported for: \(format.rawValue)")
            throw ArchiveError.unsupportedFormat(format.rawValue)
        }
    }

    // MARK: - Writable ZIP mutations & nested extraction

    /// Validates an archive entry path against Zip Slip (`..`, leading `/`, `:`, or `.` components).
    package static func validateArchivePath(_ path: String, allowEmpty: Bool = false) throws -> String {
        if path.isEmpty {
            if allowEmpty { return "" }
            throw ArchiveError.extractionFailed("Unsafe archive path: empty path")
        }
        guard !path.hasPrefix("/"), !path.hasPrefix("\\"), !path.contains(":") else {
            throw ArchiveError.extractionFailed("Unsafe archive path: \(path)")
        }
        let components = path.split(separator: "/", omittingEmptySubsequences: false)
        for component in components {
            if component == ".." || component == "." {
                throw ArchiveError.extractionFailed("Unsafe archive path: \(path)")
            }
            if component.contains("\\") {
                throw ArchiveError.extractionFailed("Unsafe archive path: \(path)")
            }
        }
        return path
    }

    private func ensureZipFormat(_ archiveURL: URL) throws {
        guard let format = Self.detectFormat(for: archiveURL) else {
            throw ArchiveError.unsupportedFormat(archiveURL.pathExtension.lowercased())
        }
        guard format == .zip else {
            throw ArchiveError.unsupportedFormat(format.rawValue)
        }
    }

    private func normalizeSubpath(_ subpath: String) throws -> String {
        let trimmed = subpath.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return "" }
        _ = try Self.validateArchivePath(trimmed)
        let stripped = trimmed.hasSuffix("/") ? String(trimmed.dropLast()) : trimmed
        let normalized = stripped
            .split(separator: "/", omittingEmptySubsequences: true)
            .map(String.init)
            .joined(separator: "/")
        return normalized.isEmpty ? "" : normalized
    }

    private func verifyZipIntegrity(at url: URL) throws {
        let archive: ZIPFoundation.Archive
        do {
            archive = try ZIPFoundation.Archive(url: url, accessMode: .read)
        } catch {
            throw ArchiveError.corruptArchive
        }
        for entry in archive {
            do {
                _ = try archive.extract(entry, skipCRC32: false) { _ in }
            } catch {
                throw ArchiveError.corruptArchive
            }
        }
    }

    private func mutateZipAtomically(
        at zipURL: URL,
        _ mutate: (ZIPFoundation.Archive) throws -> Void
    ) throws {
        try ensureZipFormat(zipURL)
        guard fileManager.fileExists(atPath: zipURL.path) else {
            throw ArchiveError.corruptArchive
        }

        let parentDir = zipURL.deletingLastPathComponent()
        let tempURL = parentDir.appendingPathComponent(".dopus-zip-\(UUID().uuidString).tmp")
        defer {
            if fileManager.fileExists(atPath: tempURL.path) {
                try? fileManager.removeItem(at: tempURL)
            }
        }

        try fileManager.copyItem(at: zipURL, to: tempURL)

        do {
            let archive = try ZIPFoundation.Archive(url: tempURL, accessMode: .update)
            try mutate(archive)
        } catch let error as ArchiveError {
            throw error
        } catch {
            throw ArchiveError.corruptArchive
        }

        try verifyZipIntegrity(at: tempURL)
        _ = try fileManager.replaceItemAt(zipURL, withItemAt: tempURL)
    }

    private func addFileOrDirectory(
        _ source: URL,
        to archive: ZIPFoundation.Archive,
        rootEntryPath: String
    ) throws {
        _ = try Self.validateArchivePath(rootEntryPath)
        var isDir: ObjCBool = false
        guard fileManager.fileExists(atPath: source.path, isDirectory: &isDir) else {
            throw ArchiveError.cannotCreateArchive
        }

        if isDir.boolValue {
            let dirPath = rootEntryPath.hasSuffix("/") ? rootEntryPath : rootEntryPath + "/"
            try replaceOrAddDirectoryEntry(path: dirPath, in: archive)

            let enumerator = fileManager.enumerator(
                at: source,
                includingPropertiesForKeys: [.isDirectoryKey],
                options: []
            )
            let sourcePrefix = source.standardizedFileURL.path + "/"

            while let item = enumerator?.nextObject() as? URL {
                try Task.checkCancellation()
                let itemPath = item.standardizedFileURL.path
                guard itemPath.hasPrefix(sourcePrefix) else { continue }
                let relative = String(itemPath.dropFirst(sourcePrefix.count))
                let values = try item.resourceValues(forKeys: [.isDirectoryKey])
                if values.isDirectory == true {
                    let entryPath = dirPath + relative + "/"
                    _ = try Self.validateArchivePath(entryPath)
                    try replaceOrAddDirectoryEntry(path: entryPath, in: archive)
                } else {
                    let entryPath = dirPath + relative
                    _ = try Self.validateArchivePath(entryPath)
                    if let existing = archive[entryPath] {
                        try archive.remove(existing)
                    }
                    try archive.addEntry(with: entryPath, fileURL: item)
                }
            }
        } else {
            if let existing = archive[rootEntryPath] {
                try archive.remove(existing)
            }
            try archive.addEntry(with: rootEntryPath, fileURL: source)
        }
    }

    private func replaceOrAddDirectoryEntry(path: String, in archive: ZIPFoundation.Archive) throws {
        let dirPath = path.hasSuffix("/") ? path : path + "/"
        if archive[dirPath] != nil {
            return
        }
        try archive.addEntry(
            with: dirPath,
            type: .directory,
            uncompressedSize: Int64(0),
            provider: { _, _ in Data() }
        )
    }

    /// Atomically adds files or folders into an existing `.zip` archive under optional `subpath`.
    package func addEntries(_ sources: [URL], to zipURL: URL, inside subpath: String = "") async throws {
        let prefix = try normalizeSubpath(subpath)
        guard !sources.isEmpty else { return }

        try mutateZipAtomically(at: zipURL) { archive in
            if !prefix.isEmpty {
                var current = ""
                for component in prefix.split(separator: "/") {
                    current += String(component) + "/"
                    try replaceOrAddDirectoryEntry(path: current, in: archive)
                }
            }
            for source in sources {
                try Task.checkCancellation()
                let entryName = source.lastPathComponent
                let entryPath = prefix.isEmpty ? entryName : prefix + "/" + entryName
                try addFileOrDirectory(source, to: archive, rootEntryPath: entryPath)
            }
        }
    }

    private func removeEntries(matching paths: [String], from archive: ZIPFoundation.Archive) throws {
        // Re-lookup each entry fresh before removal because ZIPFoundation.Archive.remove
        // rewrites the archive and shifts byte offsets for all remaining entries.
        for path in paths {
            try Task.checkCancellation()
            while let fresh = archive.first(where: { $0.path == path }) {
                try archive.remove(fresh)
            }
        }
    }

    /// Atomically removes the specified entry paths (and descendants for folders) from a `.zip` archive.
    package func removeEntries(_ entryPaths: [String], from zipURL: URL) async throws {
        for path in entryPaths {
            _ = try Self.validateArchivePath(path)
        }
        guard !entryPaths.isEmpty else { return }

        try mutateZipAtomically(at: zipURL) { archive in
            let normalizedTargets = entryPaths.map { path -> (exact: String, prefix: String) in
                let trimmed = path.hasSuffix("/") ? String(path.dropLast()) : path
                return (trimmed, trimmed + "/")
            }

            let pathsToRemove = archive.compactMap { entry -> String? in
                let entryPath = entry.path
                let entryNoSlash = entryPath.hasSuffix("/") ? String(entryPath.dropLast()) : entryPath
                let matches = normalizedTargets.contains { target in
                    entryPath == target.exact
                        || entryPath == target.prefix
                        || entryNoSlash == target.exact
                        || entryPath.hasPrefix(target.prefix)
                }
                return matches ? entryPath : nil
            }

            try removeEntries(matching: pathsToRemove, from: archive)
        }
    }

    /// Atomically renames a file or folder entry inside a `.zip` archive.
    package func renameEntry(_ oldPath: String, to newName: String, in zipURL: URL) async throws {
        _ = try Self.validateArchivePath(oldPath)
        let trimmedName = newName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedName.isEmpty,
              trimmedName != ".",
              trimmedName != "..",
              !trimmedName.contains("/"),
              !trimmedName.contains("\\"),
              !trimmedName.contains(":") else {
            throw ArchiveError.extractionFailed("Unsafe entry name: \(newName)")
        }

        let stagingRoot = fileManager.temporaryDirectory
            .appendingPathComponent("DOpusZipRename-\(UUID().uuidString)", isDirectory: true)
        defer {
            try? fileManager.removeItem(at: stagingRoot)
        }

        try mutateZipAtomically(at: zipURL) { archive in
            let oldNoSlash = oldPath.hasSuffix("/") ? String(oldPath.dropLast()) : oldPath
            let oldDirPrefix = oldNoSlash + "/"

            let matched = archive.filter { entry in
                entry.path == oldPath
                    || entry.path == oldNoSlash
                    || entry.path == oldDirPrefix
                    || entry.path.hasPrefix(oldDirPrefix)
            }
            guard !matched.isEmpty else {
                throw ArchiveError.extractionFailed("Archive entry not found: \(oldPath)")
            }

            let parentPath: String
            if let slashIdx = oldNoSlash.lastIndex(of: "/") {
                parentPath = String(oldNoSlash[...slashIdx])
            } else {
                parentPath = ""
            }
            let newBase = parentPath + trimmedName
            let newDirPrefix = newBase + "/"

            if newBase == oldNoSlash {
                return
            }

            let matchedSet = Set(matched.map(\.path))
            let hasCollision = archive.contains { entry in
                guard !matchedSet.contains(entry.path) else { return false }
                return entry.path == newBase
                    || entry.path == newDirPrefix
                    || entry.path.hasPrefix(newDirPrefix)
            }
            if hasCollision {
                throw ArchiveError.extractionFailed("An entry named '\(trimmedName)' already exists.")
            }

            try fileManager.createDirectory(at: stagingRoot, withIntermediateDirectories: true)

            var pendingFiles: [(newPath: String, tempFile: URL)] = []
            var pendingDirs: [String] = []

            for (idx, entry) in matched.enumerated() {
                try Task.checkCancellation()
                let updatedPath: String
                if entry.path == oldNoSlash {
                    updatedPath = newBase
                } else if entry.path == oldDirPrefix {
                    updatedPath = newDirPrefix
                } else if entry.path.hasPrefix(oldDirPrefix) {
                    updatedPath = newDirPrefix + String(entry.path.dropFirst(oldDirPrefix.count))
                } else {
                    updatedPath = newBase + (entry.type == .directory ? "/" : "")
                }
                _ = try Self.validateArchivePath(updatedPath)

                if entry.type == .directory {
                    pendingDirs.append(updatedPath.hasSuffix("/") ? updatedPath : updatedPath + "/")
                } else {
                    let tempFile = stagingRoot.appendingPathComponent("entry-\(idx)")
                    _ = try archive.extract(entry, to: tempFile)
                    pendingFiles.append((updatedPath, tempFile))
                }
            }

            try removeEntries(matching: matched.map(\.path), from: archive)
            for dirPath in pendingDirs.sorted() {
                try replaceOrAddDirectoryEntry(path: dirPath, in: archive)
            }
            for item in pendingFiles {
                try archive.addEntry(with: item.newPath, fileURL: item.tempFile)
            }
        }
    }

    /// Atomically creates a folder (and any missing parent folders) inside a `.zip` archive.
    package func createFolder(_ folderPath: String, in zipURL: URL) async throws {
        let normalized = try normalizeSubpath(folderPath)
        guard !normalized.isEmpty else {
            throw ArchiveError.extractionFailed("Folder path cannot be empty.")
        }

        try mutateZipAtomically(at: zipURL) { archive in
            var current = ""
            for component in normalized.split(separator: "/") {
                current += String(component) + "/"
                try replaceOrAddDirectoryEntry(path: current, in: archive)
            }
        }
    }

    /// Extracts a single archive entry into a disposable `DOpusNestedArchives` temp directory
    /// for nested archive browsing or preview.
    package func extractEntryToTemp(_ entry: ArchiveEntry, from archiveURL: URL) async throws -> URL {
        _ = try Self.validateArchivePath(entry.id)
        let sessionDir = fileManager.temporaryDirectory
            .appendingPathComponent("DOpusNestedArchives", isDirectory: true)
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        try fileManager.createDirectory(at: sessionDir, withIntermediateDirectories: true)

        do {
            try await extract([entry], from: archiveURL, to: sessionDir)
            let resolvedBase = sessionDir.standardizedFileURL.path
            let extractedURL = sessionDir.appendingPathComponent(entry.id).standardizedFileURL
            guard extractedURL.path == resolvedBase || extractedURL.path.hasPrefix(resolvedBase + "/") else {
                throw ArchiveError.extractionFailed("Unsafe archive path: \(entry.id)")
            }
            guard fileManager.fileExists(atPath: extractedURL.path) else {
                throw ArchiveError.extractionFailed("Entry not found after extraction: \(entry.id)")
            }
            return extractedURL
        } catch {
            try? fileManager.removeItem(at: sessionDir)
            throw error
        }
    }

    // MARK: - ZIP implementation (ZIPFoundation on all platforms)

    private func listZipArchive(_ url: URL) throws -> [ArchiveEntry] {
        let archive: ZIPFoundation.Archive
        do {
            archive = try ZIPFoundation.Archive(url: url, accessMode: .read)
        } catch {
            throw ArchiveError.corruptArchive
        }

        var results: [ArchiveEntry] = []
        for entry in archive {
            let isDirectory = entry.type == .directory
            let modDate = (entry.fileAttributes[.modificationDate] as? Date) ?? Date()
            let path = entry.path

            results.append(ArchiveEntry(
                path: path,
                name: URL(fileURLWithPath: path).lastPathComponent,
                size: isDirectory ? 0 : Int64(entry.uncompressedSize),
                compressedSize: Int64(entry.compressedSize),
                modificationDate: modDate,
                isDirectory: isDirectory
            ))
        }

        return results.sorted { $0.id < $1.id }
    }

    private func extractZipArchive(
        from archiveURL: URL,
        to destination: URL,
        entries: [ArchiveEntry]
    ) throws {
        let archive: ZIPFoundation.Archive
        do {
            archive = try ZIPFoundation.Archive(url: archiveURL, accessMode: .read)
        } catch {
            throw ArchiveError.corruptArchive
        }

        let resolvedDest = destination.standardizedFileURL.path
        let selectedIDs = Set(entries.map(\.id))

        for entry in archive {
            try Task.checkCancellation()

            if !selectedIDs.isEmpty {
                let exact = selectedIDs.contains(entry.path)
                let inside = selectedIDs.contains { prefix in
                    let normalizedPrefix = prefix.hasSuffix("/") ? prefix : prefix + "/"
                    return entry.path.hasPrefix(normalizedPrefix)
                }
                if !exact && !inside {
                    continue
                }
            }

            // Zip Slip guard: reject absolute paths and `..` traversal escaping destination.
            guard !entry.path.hasPrefix("/") else {
                throw ArchiveError.extractionFailed("Unsafe archive path: \(entry.path)")
            }
            let target = destination.appendingPathComponent(entry.path).standardizedFileURL
            guard target.path == resolvedDest || target.path.hasPrefix(resolvedDest + "/") else {
                throw ArchiveError.extractionFailed("Unsafe archive path: \(entry.path)")
            }

            if entry.type == .directory {
                try fileManager.createDirectory(at: target, withIntermediateDirectories: true)
            } else {
                try fileManager.createDirectory(
                    at: target.deletingLastPathComponent(),
                    withIntermediateDirectories: true
                )
                if fileManager.fileExists(atPath: target.path) {
                    try fileManager.removeItem(at: target)
                }
                do {
                    _ = try archive.extract(
                        entry,
                        to: target,
                        symlinksValidWithin: destination.standardizedFileURL
                    )
                } catch {
                    throw ArchiveError.extractionFailed(error.localizedDescription)
                }
            }
        }

        logger.debug("successfully extracted zip archive")
    }

    private func createZipArchive(at destinationURL: URL, from sources: [URL]) throws {
        guard !sources.isEmpty else {
            throw ArchiveError.cannotCreateArchive
        }

        let parentDir = destinationURL.deletingLastPathComponent()
        let tempURL = parentDir.appendingPathComponent(".dopus-zip-\(UUID().uuidString).tmp")
        defer {
            if fileManager.fileExists(atPath: tempURL.path) {
                try? fileManager.removeItem(at: tempURL)
            }
        }

        let archive: ZIPFoundation.Archive
        do {
            archive = try ZIPFoundation.Archive(url: tempURL, accessMode: .create)
        } catch {
            throw ArchiveError.cannotCreateArchive
        }

        for source in sources {
            try addSource(source, to: archive, rootName: source.lastPathComponent)
        }

        if fileManager.fileExists(atPath: destinationURL.path) {
            _ = try fileManager.replaceItemAt(destinationURL, withItemAt: tempURL)
        } else {
            try fileManager.moveItem(at: tempURL, to: destinationURL)
        }

        logger.debug("successfully created zip archive: \(destinationURL.path)")
    }

    private func addSource(_ source: URL, to archive: ZIPFoundation.Archive, rootName: String) throws {
        let baseURL = source.deletingLastPathComponent()
        var isDir: ObjCBool = false
        guard fileManager.fileExists(atPath: source.path, isDirectory: &isDir) else {
            throw ArchiveError.cannotCreateArchive
        }

        if isDir.boolValue {
            let rootDirPath = rootName.hasSuffix("/") ? rootName : rootName + "/"
            try archive.addEntry(with: rootDirPath, relativeTo: baseURL)

            let enumerator = fileManager.enumerator(
                at: source,
                includingPropertiesForKeys: [.isDirectoryKey],
                options: []
            )
            let sourcePrefix = source.standardizedFileURL.path + "/"

            while let item = enumerator?.nextObject() as? URL {
                let itemPath = item.standardizedFileURL.path
                guard itemPath.hasPrefix(sourcePrefix) else { continue }
                let relative = String(itemPath.dropFirst(sourcePrefix.count))
                let values = try item.resourceValues(forKeys: [.isDirectoryKey])
                let entryPath = rootName + "/" + relative + (values.isDirectory == true ? "/" : "")
                try archive.addEntry(with: entryPath, relativeTo: baseURL)
            }
        } else {
            try archive.addEntry(with: rootName, relativeTo: baseURL)
        }
    }

    // MARK: - macOS TAR / 7z implementations

    #if os(macOS)
    private struct ProcessResult: Sendable {
        let status: Int32
        let stdout: Data
        let stderr: Data
    }

    private static func runProcess(executable: String, arguments: [String]) async throws -> ProcessResult {
        final class ProcessBox: @unchecked Sendable {
            let process = Process()
            private let lock = NSLock()
            private var cancelled = false

            func startOrCancel() throws -> Bool {
                lock.lock()
                defer { lock.unlock() }
                if cancelled { return false }
                try process.run()
                return true
            }

            func cancel() {
                lock.lock()
                cancelled = true
                let running = process.isRunning
                lock.unlock()
                if running {
                    process.terminate()
                }
            }
        }
        let box = ProcessBox()
        box.process.executableURL = URL(fileURLWithPath: executable)
        box.process.arguments = arguments
        box.process.standardInput = FileHandle.nullDevice

        let stdoutPipe = Pipe()
        let stderrPipe = Pipe()
        box.process.standardOutput = stdoutPipe
        box.process.standardError = stderrPipe

        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                DispatchQueue.global(qos: .userInitiated).async {
                    let group = DispatchGroup()
                    final class DataBox: @unchecked Sendable { var data = Data() }
                    let outBox = DataBox()
                    let errBox = DataBox()

                    do {
                        guard try box.startOrCancel() else {
                            continuation.resume(throwing: CancellationError())
                            return
                        }
                    } catch {
                        continuation.resume(throwing: error)
                        return
                    }

                    group.enter()
                    DispatchQueue.global(qos: .userInitiated).async {
                        outBox.data = stdoutPipe.fileHandleForReading.readDataToEndOfFile()
                        group.leave()
                    }
                    group.enter()
                    DispatchQueue.global(qos: .userInitiated).async {
                        errBox.data = stderrPipe.fileHandleForReading.readDataToEndOfFile()
                        group.leave()
                    }

                    box.process.waitUntilExit()
                    group.wait()

                    continuation.resume(returning: ProcessResult(
                        status: box.process.terminationStatus,
                        stdout: outBox.data,
                        stderr: errBox.data
                    ))
                }
            }
        } onCancel: {
            box.cancel()
        }
    }

    private func listTarArchive(_ url: URL, flag: String) async throws -> [ArchiveEntry] {
        let result = try await Self.runProcess(
            executable: "/usr/bin/tar",
            arguments: [flag, url.path]
        )
        guard result.status == 0 else {
            throw ArchiveError.corruptArchive
        }
        guard let output = String(data: result.stdout, encoding: .utf8) else { return [] }
        return Self.parseTarListing(output)
    }

    package static func parseTarListing(_ output: String) -> [ArchiveEntry] {
        var entries: [ArchiveEntry] = []
        let lines = output.split(separator: "\n", omittingEmptySubsequences: true)

        for line in lines {
            let path = String(line).trimmingCharacters(in: CharacterSet(charactersIn: "\r"))
            guard !path.isEmpty else { continue }

            let isDir = path.hasSuffix("/")
            let name = URL(fileURLWithPath: path).lastPathComponent

            entries.append(ArchiveEntry(
                path: path,
                name: name,
                size: 0,
                compressedSize: 0,
                modificationDate: Date(),
                isDirectory: isDir
            ))
        }

        return entries
    }

    private func extractTarArchive(
        from archiveURL: URL,
        to destination: URL,
        flag: String,
        entries: [ArchiveEntry]
    ) async throws {
        var args = [flag, archiveURL.path, "-C", destination.path]
        if !entries.isEmpty {
            args.append("--")
            args.append(contentsOf: entries.map(\.id))
        }

        let result = try await Self.runProcess(executable: "/usr/bin/tar", arguments: args)
        guard result.status == 0 else {
            let errText = String(data: result.stderr, encoding: .utf8)?
                .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            throw ArchiveError.extractionFailed(errText.isEmpty ? "tar exited with code \(result.status)" : errText)
        }

        logger.debug("successfully extracted tar archive")
    }

    private static func find7zExecutable() -> String? {
        let candidates = [
            "/opt/homebrew/bin/7zz",
            "/opt/homebrew/bin/7z",
            "/usr/local/bin/7zz",
            "/usr/local/bin/7z",
            "/usr/bin/7z"
        ]
        return candidates.first { FileManager.default.isExecutableFile(atPath: $0) }
    }

    private func list7zArchive(_ url: URL) async throws -> [ArchiveEntry] {
        guard let executable = Self.find7zExecutable() else {
            throw ArchiveError.unsupportedFormat("7z (install 7-zip via Homebrew: brew install sevenzip)")
        }
        let result = try await Self.runProcess(executable: executable, arguments: ["l", "-slt", url.path])
        guard result.status == 0 else {
            throw ArchiveError.corruptArchive
        }
        guard let output = String(data: result.stdout, encoding: .utf8) else { return [] }
        return Self.parse7zSLTListing(output)
    }

    package static func parse7zSLTListing(_ output: String) -> [ArchiveEntry] {
        var entries: [ArchiveEntry] = []
        guard let separatorRange = output.range(of: "----------\n") else { return entries }
        let body = output[separatorRange.upperBound...]
        let blocks = body.components(separatedBy: "\n\n")

        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd HH:mm:ss"

        for block in blocks {
            var path: String?
            var size: Int64 = 0
            var packedSize: Int64 = 0
            var isDir = false
            var modDate = Date()

            for line in block.split(separator: "\n") {
                if line.hasPrefix("Path = ") {
                    path = String(line.dropFirst("Path = ".count))
                } else if line.hasPrefix("Size = ") {
                    size = Int64(line.dropFirst("Size = ".count)) ?? 0
                } else if line.hasPrefix("Packed Size = ") {
                    packedSize = Int64(line.dropFirst("Packed Size = ".count)) ?? 0
                } else if line.hasPrefix("Attributes = ") {
                    let attrs = String(line.dropFirst("Attributes = ".count))
                    isDir = attrs.hasPrefix("D")
                } else if line.hasPrefix("Folder = ") {
                    if line.dropFirst("Folder = ".count) == "+" {
                        isDir = true
                    }
                } else if line.hasPrefix("Modified = ") {
                    let dateStr = String(line.dropFirst("Modified = ".count).prefix(19))
                    if let parsed = formatter.date(from: dateStr) {
                        modDate = parsed
                    }
                }
            }

            guard let entryPath = path, !entryPath.isEmpty, entryPath != ".", entryPath != ".." else {
                continue
            }
            entries.append(ArchiveEntry(
                path: entryPath,
                name: URL(fileURLWithPath: entryPath).lastPathComponent,
                size: isDir ? 0 : size,
                compressedSize: packedSize,
                modificationDate: modDate,
                isDirectory: isDir
            ))
        }

        return entries
    }

    private func extract7zArchive(
        from archiveURL: URL,
        to destination: URL,
        entries: [ArchiveEntry],
        password: String?
    ) async throws {
        guard let executable = Self.find7zExecutable() else {
            throw ArchiveError.extractionFailed("7z is not installed (brew install sevenzip)")
        }
        var args = ["x", "-y", "-o" + destination.path]
        if let pwd = password, !pwd.isEmpty {
            args.append("-p" + pwd)
        }
        args.append(archiveURL.path)
        if !entries.isEmpty {
            args.append("--")
            args.append(contentsOf: entries.map(\.id))
        }

        let result = try await Self.runProcess(executable: executable, arguments: args)
        guard result.status == 0 else {
            let errText = String(data: result.stderr, encoding: .utf8)?
                .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            throw ArchiveError.extractionFailed(errText.isEmpty ? "7z exited with code \(result.status)" : errText)
        }

        logger.debug("successfully extracted 7z archive")
    }
    #endif
}
