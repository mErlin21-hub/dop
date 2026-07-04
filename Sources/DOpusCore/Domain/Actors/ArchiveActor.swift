import Foundation
import OSLog
#if !os(macOS)
import ZIPFoundation
#endif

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
/// Currently supports zip via system tools; libarchive binding to follow for tar/7z.
#if os(macOS)
package actor ArchiveActor {

    private let logger = Logger(subsystem: "com.rvandlik.dopus", category: "archive")
    private let fileManager = FileManager.default
    private let cacheDir: URL

    package init() {
        let cacheBase = fileManager.urls(for: .cachesDirectory, in: .userDomainMask)[0]
        self.cacheDir = cacheBase.appendingPathComponent("com.rvandlik.dopus/Archives", isDirectory: true)
        try? fileManager.createDirectory(at: cacheDir, withIntermediateDirectories: true)
    }

    /// List entries in an archive without extracting.
    /// Returns array of ArchiveEntry objects.
    package func list(_ archiveURL: URL) async throws -> [ArchiveEntry] {
        logger.debug("listing archive: \(archiveURL.path)")

        let ext = archiveURL.pathExtension.lowercased()
        switch ext {
        case "zip":
            return try listZipArchive(archiveURL)
        case "tar":
            return try listTarArchive(archiveURL)
        case "gz", "tgz":
            return try listTarGzArchive(archiveURL)
        case "bz2", "tbz2", "tbz":
            return try listTarBz2Archive(archiveURL)
        case "xz", "txz":
            return try listTarXzArchive(archiveURL)
        case "7z":
            return try list7zArchive(archiveURL)
        default:
            throw ArchiveError.unsupportedFormat(ext)
        }
    }

    /// Extract specific entries from archive to destination.
    package func extract(
        _ entries: [ArchiveEntry],
        from archiveURL: URL,
        to destination: URL,
        password: String? = nil
    ) async throws {
        logger.debug("extracting \(entries.count) entries from \(archiveURL.path)")

        try fileManager.createDirectory(at: destination, withIntermediateDirectories: true)

        let ext = archiveURL.pathExtension.lowercased()
        switch ext {
        case "zip":
            try extractZipArchive(from: archiveURL, to: destination, entries: entries)
        case "tar":
            try extractTarArchive(from: archiveURL, to: destination)
        case "gz", "tgz":
            try extractTarGzArchive(from: archiveURL, to: destination)
        case "bz2", "tbz2", "tbz":
            try extractTarBz2Archive(from: archiveURL, to: destination)
        case "xz", "txz":
            try extractTarXzArchive(from: archiveURL, to: destination)
        case "7z":
            try extract7zArchive(from: archiveURL, to: destination, password: password)
        default:
            logger.warning("archive extraction not yet supported for: \(ext)")
            throw ArchiveError.unsupportedFormat(ext)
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

    // MARK: - ZIP implementation (system ditto command)

    private func listZipArchive(_ url: URL) throws -> [ArchiveEntry] {
        // Use 'unzip -l' to list archive contents
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/unzip")
        process.arguments = ["-l", url.path]

        let pipe = Pipe()
        process.standardOutput = pipe
        try process.run()
        process.waitUntilExit()

        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        guard let output = String(data: data, encoding: .utf8) else { return [] }

        var entries: [ArchiveEntry] = []
        let lines = output.split(separator: "\n").dropFirst(3).dropLast()  // skip header/footer

        for line in lines {
            let parts = line.split(separator: " ", omittingEmptySubsequences: true)
            guard parts.count >= 4 else { continue }

            let name = String(parts.last ?? "")
            let size = Int64(parts[0]) ?? 0
            let isDir = name.hasSuffix("/")

            entries.append(ArchiveEntry(
                path: name,
                name: URL(fileURLWithPath: name).lastPathComponent,
                size: size,
                compressedSize: 0,
                modificationDate: Date(),
                isDirectory: isDir
            ))
        }

        return entries
    }

    private func extractZipArchive(
        from archiveURL: URL,
        to destination: URL,
        entries: [ArchiveEntry]
    ) throws {
        // Use 'ditto -x' for extraction
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/ditto")
        process.arguments = ["-x", "-k", archiveURL.path, destination.path]

        try process.run()
        process.waitUntilExit()

        if process.terminationStatus != 0 {
            throw ArchiveError.extractionFailed("ditto exited with code \(process.terminationStatus)")
        }

        logger.debug("successfully extracted archive")
    }

    private func createZipArchive(at destinationURL: URL, from sources: [URL]) throws {
        // Use 'ditto -c -k' for creating zip
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/ditto")

        var args = ["-c", "-k", "--sequesterRsrc", "--keepParent"]
        for source in sources {
            args.append(source.path)
        }
        args.append(destinationURL.path)

        process.arguments = args

        try process.run()
        process.waitUntilExit()

        if process.terminationStatus != 0 {
            throw ArchiveError.cannotCreateArchive
        }

        logger.debug("successfully created archive: \(destinationURL.path)")
    }

    // MARK: - TAR implementation

    private func listTarArchive(_ url: URL) throws -> [ArchiveEntry] {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/tar")
        process.arguments = ["-tf", url.path]

        let pipe = Pipe()
        process.standardOutput = pipe
        try process.run()
        process.waitUntilExit()

        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        guard let output = String(data: data, encoding: .utf8) else { return [] }

        return parseTarListing(output)
    }

    private func listTarGzArchive(_ url: URL) throws -> [ArchiveEntry] {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/tar")
        process.arguments = ["-tzf", url.path]

        let pipe = Pipe()
        process.standardOutput = pipe
        try process.run()
        process.waitUntilExit()

        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        guard let output = String(data: data, encoding: .utf8) else { return [] }

        return parseTarListing(output)
    }

    private func listTarBz2Archive(_ url: URL) throws -> [ArchiveEntry] {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/tar")
        process.arguments = ["-tjf", url.path]

        let pipe = Pipe()
        process.standardOutput = pipe
        try process.run()
        process.waitUntilExit()

        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        guard let output = String(data: data, encoding: .utf8) else { return [] }

        return parseTarListing(output)
    }

    private func listTarXzArchive(_ url: URL) throws -> [ArchiveEntry] {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/tar")
        process.arguments = ["-tJf", url.path]

        let pipe = Pipe()
        process.standardOutput = pipe
        try process.run()
        process.waitUntilExit()

        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        guard let output = String(data: data, encoding: .utf8) else { return [] }

        return parseTarListing(output)
    }

    private func list7zArchive(_ url: URL) throws -> [ArchiveEntry] {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/7z")
        process.arguments = ["l", url.path]

        let pipe = Pipe()
        process.standardOutput = pipe
        try process.run()
        process.waitUntilExit()

        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        guard let output = String(data: data, encoding: .utf8) else { return [] }

        return parse7zListing(output)
    }

    private func parseTarListing(_ output: String) -> [ArchiveEntry] {
        var entries: [ArchiveEntry] = []
        let lines = output.split(separator: "\n", omittingEmptySubsequences: true)

        for line in lines {
            let path = String(line).trimmingCharacters(in: .whitespaces)
            guard !path.isEmpty else { continue }

            let isDir = path.hasSuffix("/")
            let name = URL(fileURLWithPath: path).lastPathComponent

            entries.append(ArchiveEntry(
                path: path,
                name: isDir ? String(name.dropLast()) : name,
                size: 0,
                compressedSize: 0,
                modificationDate: Date(),
                isDirectory: isDir
            ))
        }

        return entries
    }

    private func parse7zListing(_ output: String) -> [ArchiveEntry] {
        var entries: [ArchiveEntry] = []
        let lines = output.split(separator: "\n")
        var foundHeader = false

        for line in lines {
            let lineStr = String(line).trimmingCharacters(in: .whitespaces)

            // Look for the header line that starts listing
            if lineStr.contains("---") && lineStr.contains("----") {
                foundHeader = true
                continue
            }

            if !foundHeader || lineStr.isEmpty { continue }

            // Parse 7z list output (Date Time Attr Size CompressedSize Name)
            let parts = lineStr.split(separator: " ", maxSplits: 6, omittingEmptySubsequences: true)
            guard parts.count >= 6 else { continue }

            let name = String(parts.last ?? "")
            if name == "." || name == ".." { continue }

            let sizeStr = String(parts[4])
            let size = Int64(sizeStr) ?? 0
            let isDir = name.hasSuffix("/")

            entries.append(ArchiveEntry(
                path: name,
                name: isDir ? String(name.dropLast()) : name,
                size: size,
                compressedSize: 0,
                modificationDate: Date(),
                isDirectory: isDir
            ))
        }

        return entries
    }

    private func extractTarArchive(from archiveURL: URL, to destination: URL) throws {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/tar")
        process.arguments = ["-xf", archiveURL.path, "-C", destination.path]

        try process.run()
        process.waitUntilExit()

        if process.terminationStatus != 0 {
            throw ArchiveError.extractionFailed("tar exited with code \(process.terminationStatus)")
        }

        logger.debug("successfully extracted tar archive")
    }

    private func extractTarGzArchive(from archiveURL: URL, to destination: URL) throws {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/tar")
        process.arguments = ["-xzf", archiveURL.path, "-C", destination.path]

        try process.run()
        process.waitUntilExit()

        if process.terminationStatus != 0 {
            throw ArchiveError.extractionFailed("tar -xzf exited with code \(process.terminationStatus)")
        }

        logger.debug("successfully extracted tar.gz archive")
    }

    private func extractTarBz2Archive(from archiveURL: URL, to destination: URL) throws {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/tar")
        process.arguments = ["-xjf", archiveURL.path, "-C", destination.path]

        try process.run()
        process.waitUntilExit()

        if process.terminationStatus != 0 {
            throw ArchiveError.extractionFailed("tar -xjf exited with code \(process.terminationStatus)")
        }

        logger.debug("successfully extracted tar.bz2 archive")
    }

    private func extractTarXzArchive(from archiveURL: URL, to destination: URL) throws {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/tar")
        process.arguments = ["-xJf", archiveURL.path, "-C", destination.path]

        try process.run()
        process.waitUntilExit()

        if process.terminationStatus != 0 {
            throw ArchiveError.extractionFailed("tar -xJf exited with code \(process.terminationStatus)")
        }

        logger.debug("successfully extracted tar.xz archive")
    }

    private func extract7zArchive(from archiveURL: URL, to destination: URL, password: String?) throws {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/7z")

        var args = ["x", "-o" + destination.path]
        if let pwd = password {
            args.append("-p" + pwd)
        }
        args.append(archiveURL.path)

        process.arguments = args

        try process.run()
        process.waitUntilExit()

        if process.terminationStatus != 0 {
            throw ArchiveError.extractionFailed("7z exited with code \(process.terminationStatus)")
        }

        logger.debug("successfully extracted 7z archive")
    }
}
#else
package actor ArchiveActor {
    private let logger = Logger(subsystem: "com.rvandlik.dopus", category: "archive")
    private let fileManager = FileManager.default

    package init() {}

    package func list(_ archiveURL: URL) async throws -> [ArchiveEntry] {
        let ext = archiveURL.pathExtension.lowercased()
        guard ext == "zip" else {
            throw ArchiveError.unsupportedFormat(ext)
        }

        guard let archive = Archive(url: archiveURL, accessMode: .read) else {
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

    package func extract(
        _ entries: [ArchiveEntry],
        from archiveURL: URL,
        to destination: URL,
        password: String? = nil
    ) async throws {
        _ = password
        let ext = archiveURL.pathExtension.lowercased()
        guard ext == "zip" else {
            throw ArchiveError.unsupportedFormat(ext)
        }

        guard let archive = Archive(url: archiveURL, accessMode: .read) else {
            throw ArchiveError.corruptArchive
        }

        try fileManager.createDirectory(at: destination, withIntermediateDirectories: true)

        let selected = Set(entries.map(\.id))

        for entry in archive {
            if !selected.isEmpty {
                let exact = selected.contains(entry.path)
                let inside = selected.contains { prefix in
                    entry.path.hasPrefix(prefix + "/")
                }
                if !exact && !inside {
                    continue
                }
            }

            let target = destination.appendingPathComponent(entry.path)
            try fileManager.createDirectory(
                at: target.deletingLastPathComponent(),
                withIntermediateDirectories: true
            )
            _ = try archive.extract(entry, to: target)
        }

        logger.debug("successfully extracted selected entries from zip archive")
    }

    package func create(
        at destinationURL: URL,
        format: ArchiveFormat,
        from sources: [URL]
    ) async throws {
        guard format == .zip else {
            throw ArchiveError.unsupportedFormat(format.rawValue)
        }
        guard !sources.isEmpty else {
            throw ArchiveError.cannotCreateArchive
        }

        if fileManager.fileExists(atPath: destinationURL.path) {
            try fileManager.removeItem(at: destinationURL)
        }

        guard let archive = Archive(url: destinationURL, accessMode: .create) else {
            throw ArchiveError.cannotCreateArchive
        }

        for source in sources {
            try addSource(source, to: archive, rootName: source.lastPathComponent)
        }

        logger.debug("successfully created zip archive")
    }

    private func addSource(_ source: URL, to archive: Archive, rootName: String) throws {
        var isDir: ObjCBool = false
        guard fileManager.fileExists(atPath: source.path, isDirectory: &isDir) else { return }

        if isDir.boolValue {
            let enumerator = fileManager.enumerator(
                at: source,
                includingPropertiesForKeys: [.isDirectoryKey],
                options: [.skipsHiddenFiles]
            )

            while let item = enumerator?.nextObject() as? URL {
                let values = try item.resourceValues(forKeys: [.isDirectoryKey])
                if values.isDirectory == true { continue }

                let relative = item.path.replacingOccurrences(of: source.path + "/", with: "")
                let entryPath = rootName + "/" + relative
                try archive.addEntry(with: entryPath, relativeTo: source)
            }
        } else {
            try archive.addEntry(with: rootName, relativeTo: source.deletingLastPathComponent())
        }
    }
}
#endif
