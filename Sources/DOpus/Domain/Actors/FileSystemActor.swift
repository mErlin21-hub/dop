import Foundation

enum FileCopyError: LocalizedError {
    case destinationNotDirectory(URL)
    case sourceMissing(URL)
    case sameSourceAndDestination(URL)
    case overwriteFailed(source: URL, destination: URL, underlying: Error)
    case copyFailed(source: URL, destination: URL, underlying: Error)

    var errorDescription: String? {
        switch self {
        case .destinationNotDirectory(let url):
            return "Destination is not a folder: \(url.path)"
        case .sourceMissing(let url):
            return "Source file is missing: \(url.path)"
        case .sameSourceAndDestination(let url):
            return "Source and destination are the same path: \(url.path). Choose a different destination folder."
        case .overwriteFailed(let source, let destination, let underlying):
            return "Failed to overwrite while copying \(source.lastPathComponent) to \(destination.path): \(underlying.localizedDescription)"
        case .copyFailed(let source, let destination, let underlying):
            return "Failed to copy \(source.lastPathComponent) to \(destination.path): \(underlying.localizedDescription)"
        }
    }
}

actor FileSystemActor {
    private let fileManager = FileManager.default

    func listDirectory(_ url: URL) async throws -> [FileEntry] {
        let keys: Set<URLResourceKey> = [.isDirectoryKey, .fileSizeKey, .contentModificationDateKey]
        let urls = try fileManager.contentsOfDirectory(
            at: url,
            includingPropertiesForKeys: Array(keys),
            options: [.skipsPackageDescendants, .skipsHiddenFiles]
        )

        var entries: [FileEntry] = []
        entries.reserveCapacity(urls.count)

        for fileURL in urls {
            let values = try fileURL.resourceValues(forKeys: keys)
            entries.append(
                FileEntry(
                    url: fileURL,
                    isDirectory: values.isDirectory ?? false,
                    size: Int64(values.fileSize ?? 0),
                    modificationDate: values.contentModificationDate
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

    func copyItems(_ sources: [URL], to destination: URL) -> AsyncThrowingStream<CopyProgress, Error> {
        AsyncThrowingStream { continuation in
            Task {
                do {
                    await DebugEventLogger.shared.log(
                        category: "filesystem",
                        action: "copy-request",
                        payload: [
                            "count": String(sources.count),
                            "destination": destination.path
                        ]
                    )

                    var isDirectory: ObjCBool = false
                    guard fileManager.fileExists(atPath: destination.path, isDirectory: &isDirectory), isDirectory.boolValue else {
                        throw FileCopyError.destinationNotDirectory(destination)
                    }

                    let total = sources.count
                    var completed = 0

                    for source in sources {
                        try Task.checkCancellation()

                        guard fileManager.fileExists(atPath: source.path) else {
                            throw FileCopyError.sourceMissing(source)
                        }

                        let destinationURL = destination.appendingPathComponent(source.lastPathComponent)
                        if source.standardizedFileURL.path == destinationURL.standardizedFileURL.path {
                            throw FileCopyError.sameSourceAndDestination(source)
                        }

                        if fileManager.fileExists(atPath: destinationURL.path) {
                            do {
                                try fileManager.removeItem(at: destinationURL)
                            } catch {
                                throw FileCopyError.overwriteFailed(source: source, destination: destinationURL, underlying: error)
                            }
                        }

                        do {
                            try fileManager.copyItem(at: source, to: destinationURL)
                        } catch {
                            throw FileCopyError.copyFailed(source: source, destination: destinationURL, underlying: error)
                        }

                        completed += 1
                        continuation.yield(
                            CopyProgress(
                                completedItems: completed,
                                totalItems: total,
                                currentName: source.lastPathComponent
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
}
