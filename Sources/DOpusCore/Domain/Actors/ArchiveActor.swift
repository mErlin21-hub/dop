import Foundation
import OSLog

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
        case "tar", "gz", "bz2", "xz", "7z":
            logger.warning("archive format not yet supported: \(ext)")
            return []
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
}
