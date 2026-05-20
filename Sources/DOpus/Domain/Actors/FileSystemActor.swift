import Foundation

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
                    let total = sources.count
                    var completed = 0

                    for source in sources {
                        try Task.checkCancellation()

                        let destinationURL = destination.appendingPathComponent(source.lastPathComponent)
                        if fileManager.fileExists(atPath: destinationURL.path) {
                            try fileManager.removeItem(at: destinationURL)
                        }

                        try fileManager.copyItem(at: source, to: destinationURL)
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
