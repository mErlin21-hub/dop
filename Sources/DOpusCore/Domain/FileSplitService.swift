import CryptoKit
import Foundation

package struct SplitResult: Sendable {
    package let partURLs: [URL]
    package let manifestURL: URL
    package let sha256: String
    package let totalBytes: Int64

    package init(partURLs: [URL], manifestURL: URL, sha256: String, totalBytes: Int64) {
        self.partURLs = partURLs
        self.manifestURL = manifestURL
        self.sha256 = sha256
        self.totalBytes = totalBytes
    }
}

package struct SplitPartDiscovery: Sendable {
    package let baseName: String
    package let partURLs: [URL]
    package let manifestURL: URL
    package let manifestExists: Bool
    package let totalBytes: Int64
}

package enum FileSplitError: LocalizedError, Sendable {
    case invalidPartSize(Int64)
    case sourceNotFound(URL)
    case sourceIsDirectory(URL)
    case invalidPartFile(URL)
    case noPartsFound(URL)
    case manifestParseFailed(URL)
    case checksumMismatch(expected: String, actual: String)
    case ioFailed(String)

    package var errorDescription: String? {
        switch self {
        case .invalidPartSize(let size):
            return "Part size must be greater than zero bytes (got \(size))."
        case .sourceNotFound(let url):
            return "Source file not found: \(url.path)"
        case .sourceIsDirectory(let url):
            return "Cannot split a folder: \(url.lastPathComponent). Create an archive first."
        case .invalidPartFile(let url):
            return "Not a valid split part filename (expected .001, .002, …): \(url.lastPathComponent)"
        case .noPartsFound(let url):
            return "No split parts found matching \(url.lastPathComponent)."
        case .manifestParseFailed(let url):
            return "Could not parse SHA-256 manifest: \(url.lastPathComponent)"
        case .checksumMismatch(let expected, let actual):
            return "SHA-256 mismatch after combining parts (expected \(expected.prefix(12))…, got \(actual.prefix(12))…)."
        case .ioFailed(let message):
            return "File split/combine failed: \(message)"
        }
    }
}

package enum FileSplitService {
    /// Checks whether a URL looks like a split part (e.g. `file.bin.001`, `archive.tar.gz.0001`).
    package static func isSplitPartURL(_ url: URL) -> Bool {
        let ext = url.pathExtension
        guard ext.count >= 3 else { return false }
        return ext.allSatisfy { $0.isASCII && $0.isNumber }
    }

    /// Discovers sequential split parts starting at `.001` (or `.0001`, etc.) in the same folder.
    package static func discoverParts(from partURL: URL) -> SplitPartDiscovery? {
        guard isSplitPartURL(partURL) else { return nil }
        let fm = FileManager.default
        let ext = partURL.pathExtension
        let width = max(3, ext.count)
        let baseName = partURL.deletingPathExtension().lastPathComponent
        guard !baseName.isEmpty else { return nil }

        let directory = partURL.deletingLastPathComponent()
        var parts: [URL] = []
        var totalBytes: Int64 = 0
        var index = 1

        while true {
            let suffix = String(format: "%0*d", width, index)
            let candidate = directory.appendingPathComponent("\(baseName).\(suffix)")
            guard fm.fileExists(atPath: candidate.path) else { break }
            let size = (try? candidate.resourceValues(forKeys: [.fileSizeKey]))?.fileSize ?? 0
            totalBytes += Int64(size)
            parts.append(candidate)
            index += 1
        }

        guard !parts.isEmpty else { return nil }
        let manifestURL = directory.appendingPathComponent("\(baseName).sha256")
        let manifestExists = fm.fileExists(atPath: manifestURL.path)

        return SplitPartDiscovery(
            baseName: baseName,
            partURLs: parts,
            manifestURL: manifestURL,
            manifestExists: manifestExists,
            totalBytes: totalBytes
        )
    }

    /// Splits a regular file into sequential chunks `<filename>.001`, `<filename>.002`, …
    /// and writes a `<filename>.sha256` manifest. Cleans up all partial artifacts on error/cancel.
    package static func split(
        fileURL: URL,
        into outputDirectory: URL,
        partSizeBytes: Int64,
        onProgress: (@Sendable (Double) -> Void)? = nil
    ) async throws -> SplitResult {
        let task = Task.detached(priority: .userInitiated) {
            try Self.splitSync(
                fileURL: fileURL,
                into: outputDirectory,
                partSizeBytes: partSizeBytes,
                onProgress: onProgress
            )
        }
        return try await withTaskCancellationHandler {
            try await task.value
        } onCancel: {
            task.cancel()
        }
    }

    /// Combines sequential split parts starting from `.001` into `outputDirectory`.
    /// Verifies SHA-256 against `<filename>.sha256` when `verifyManifest == true` and manifest exists.
    package static func combine(
        firstPartURL: URL,
        to outputDirectory: URL,
        verifyManifest: Bool = true,
        onProgress: (@Sendable (Double) -> Void)? = nil
    ) async throws -> URL {
        let task = Task.detached(priority: .userInitiated) {
            try Self.combineSync(
                firstPartURL: firstPartURL,
                to: outputDirectory,
                verifyManifest: verifyManifest,
                onProgress: onProgress
            )
        }
        return try await withTaskCancellationHandler {
            try await task.value
        } onCancel: {
            task.cancel()
        }
    }

    // MARK: - Sync implementations (executed inside detached cancellable tasks)

    private static func splitSync(
        fileURL: URL,
        into outputDirectory: URL,
        partSizeBytes: Int64,
        onProgress: (@Sendable (Double) -> Void)?
    ) throws -> SplitResult {
        guard partSizeBytes > 0 else {
            throw FileSplitError.invalidPartSize(partSizeBytes)
        }

        let fm = FileManager.default
        var isDir: ObjCBool = false
        guard fm.fileExists(atPath: fileURL.path, isDirectory: &isDir) else {
            throw FileSplitError.sourceNotFound(fileURL)
        }
        guard !isDir.boolValue else {
            throw FileSplitError.sourceIsDirectory(fileURL)
        }

        let attrs = try fm.attributesOfItem(atPath: fileURL.path)
        let totalBytes = (attrs[.size] as? NSNumber)?.int64Value ?? 0
        let fileName = fileURL.lastPathComponent

        try fm.createDirectory(at: outputDirectory, withIntermediateDirectories: true)

        let estimatedParts = max(1, (totalBytes + partSizeBytes - 1) / partSizeBytes)
        let digitWidth = max(3, String(estimatedParts).count)

        let readHandle = try FileHandle(forReadingFrom: fileURL)
        defer { try? readHandle.close() }

        var hasher = SHA256()
        var createdParts: [URL] = []
        let manifestURL = outputDirectory.appendingPathComponent("\(fileName).sha256")
        var bytesProcessed: Int64 = 0
        let maxBuffer = 1024 * 1024

        do {
            if totalBytes == 0 {
                try Task.checkCancellation()
                let suffix = String(format: "%0*d", digitWidth, 1)
                let partURL = outputDirectory.appendingPathComponent("\(fileName).\(suffix)")
                guard fm.createFile(atPath: partURL.path, contents: Data()) else {
                    throw FileSplitError.ioFailed("Failed to create \(partURL.lastPathComponent)")
                }
                createdParts.append(partURL)
                onProgress?(1.0)
            } else {
                var partIndex = 1
                var partRemaining = partSizeBytes
                var currentHandle: FileHandle?

                defer {
                    try? currentHandle?.close()
                }

                while bytesProcessed < totalBytes {
                    try Task.checkCancellation()

                    if currentHandle == nil {
                        let suffix = String(format: "%0*d", digitWidth, partIndex)
                        let partURL = outputDirectory.appendingPathComponent("\(fileName).\(suffix)")
                        guard fm.createFile(atPath: partURL.path, contents: nil) else {
                            throw FileSplitError.ioFailed("Failed to create \(partURL.lastPathComponent)")
                        }
                        createdParts.append(partURL)
                        currentHandle = try FileHandle(forWritingTo: partURL)
                        partRemaining = partSizeBytes
                    }

                    let toRead = Int(min(Int64(maxBuffer), min(partRemaining, totalBytes - bytesProcessed)))
                    guard let chunk = try readHandle.read(upToCount: toRead), !chunk.isEmpty else {
                        break
                    }

                    hasher.update(data: chunk)
                    try currentHandle?.write(contentsOf: chunk)

                    let chunkLen = Int64(chunk.count)
                    bytesProcessed += chunkLen
                    partRemaining -= chunkLen

                    if partRemaining == 0 {
                        try currentHandle?.close()
                        currentHandle = nil
                        partIndex += 1
                    }

                    onProgress?(min(1.0, Double(bytesProcessed) / Double(totalBytes)))
                }

                try currentHandle?.close()
                currentHandle = nil
            }

            try Task.checkCancellation()
            let digest = hasher.finalize().map { String(format: "%02x", $0) }.joined()
            let manifestBody = "\(digest)  \(fileName)\n"
            guard let manifestData = manifestBody.data(using: .utf8) else {
                throw FileSplitError.ioFailed("Unable to encode manifest.")
            }
            try manifestData.write(to: manifestURL, options: .atomic)
            onProgress?(1.0)

            return SplitResult(
                partURLs: createdParts,
                manifestURL: manifestURL,
                sha256: digest,
                totalBytes: totalBytes
            )
        } catch {
            for part in createdParts {
                try? fm.removeItem(at: part)
            }
            throw error
        }
    }

    private static func combineSync(
        firstPartURL: URL,
        to outputDirectory: URL,
        verifyManifest: Bool,
        onProgress: (@Sendable (Double) -> Void)?
    ) throws -> URL {
        guard isSplitPartURL(firstPartURL) else {
            throw FileSplitError.invalidPartFile(firstPartURL)
        }
        guard let discovery = discoverParts(from: firstPartURL) else {
            throw FileSplitError.noPartsFound(firstPartURL)
        }

        let fm = FileManager.default
        try fm.createDirectory(at: outputDirectory, withIntermediateDirectories: true)

        let destinationURL = outputDirectory.appendingPathComponent(discovery.baseName)
        let tempURL = outputDirectory.appendingPathComponent(".dopus-combine-\(UUID().uuidString).tmp")
        defer {
            if fm.fileExists(atPath: tempURL.path) {
                try? fm.removeItem(at: tempURL)
            }
        }

        guard fm.createFile(atPath: tempURL.path, contents: nil) else {
            throw FileSplitError.ioFailed("Failed to create temporary output file.")
        }

        let writeHandle = try FileHandle(forWritingTo: tempURL)
        var hasher = SHA256()
        var bytesCombined: Int64 = 0
        let totalBytes = discovery.totalBytes
        let chunkSize = 1024 * 1024

        for partURL in discovery.partURLs {
            try Task.checkCancellation()
            let readHandle = try FileHandle(forReadingFrom: partURL)
            defer { try? readHandle.close() }

            while true {
                try Task.checkCancellation()
                guard let chunk = try readHandle.read(upToCount: chunkSize), !chunk.isEmpty else {
                    break
                }
                if verifyManifest && discovery.manifestExists {
                    hasher.update(data: chunk)
                }
                try writeHandle.write(contentsOf: chunk)
                bytesCombined += Int64(chunk.count)
                if totalBytes > 0 {
                    onProgress?(min(1.0, Double(bytesCombined) / Double(totalBytes)))
                }
            }
        }

        try writeHandle.close()

        if verifyManifest && discovery.manifestExists {
            let expectedHash = try parseManifestSHA256(at: discovery.manifestURL)
            let actualHash = hasher.finalize().map { String(format: "%02x", $0) }.joined()
            guard expectedHash == actualHash else {
                throw FileSplitError.checksumMismatch(expected: expectedHash, actual: actualHash)
            }
        }

        try Task.checkCancellation()
        if fm.fileExists(atPath: destinationURL.path) {
            _ = try fm.replaceItemAt(destinationURL, withItemAt: tempURL)
        } else {
            try fm.moveItem(at: tempURL, to: destinationURL)
        }

        onProgress?(1.0)
        return destinationURL
    }

    private static func parseManifestSHA256(at manifestURL: URL) throws -> String {
        let contents = try String(contentsOf: manifestURL, encoding: .utf8)
        guard let firstLine = contents
            .split(whereSeparator: \.isNewline)
            .map({ $0.trimmingCharacters(in: .whitespaces) })
            .first(where: { !$0.isEmpty }) else {
            throw FileSplitError.manifestParseFailed(manifestURL)
        }
        guard let token = firstLine.split(whereSeparator: { $0 == " " || $0 == "\t" }).first else {
            throw FileSplitError.manifestParseFailed(manifestURL)
        }
        let hex = token.lowercased()
        guard hex.count == 64, hex.allSatisfy({ $0.isHexDigit }) else {
            throw FileSplitError.manifestParseFailed(manifestURL)
        }
        return hex
    }
}
