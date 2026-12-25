import CryptoKit
import Foundation
#if os(macOS)
import Darwin
#endif

package struct FileInspection: Sendable {
    package let url: URL
    package let name: String
    package let isDirectory: Bool
    package let isSymlink: Bool
    package let symlinkTarget: String?
    package let size: Int64
    package let allocatedSize: Int64?
    package let itemCount: Int?
    package let contentTypeIdentifier: String
    package let kindDescription: String
    package let creationDate: Date?
    package let modificationDate: Date?
    package let posixPermissions: Int
    package let ownerName: String?
    package let groupName: String?
    package let tags: [String]
    package let extendedAttributes: [String]

    package var octalPermissions: String {
        String(format: "%04o", posixPermissions & 0o777)
    }

    package var symbolicPermissions: String {
        let mode = posixPermissions & 0o777
        let chars: [(Int, Character)] = [
            (0o400, "r"), (0o200, "w"), (0o100, "x"),
            (0o040, "r"), (0o020, "w"), (0o010, "x"),
            (0o004, "r"), (0o002, "w"), (0o001, "x")
        ]
        return String(chars.map { (mode & $0.0) != 0 ? $0.1 : "-" })
    }
}

package enum FileInspectorService {
    package static func inspect(_ url: URL, calculateFolderSize: Bool = true) async throws -> FileInspection {
        let task = Task.detached(priority: .userInitiated) {
            try Task.checkCancellation()
            let fm = FileManager.default
            var keys: Set<URLResourceKey> = [
                .isDirectoryKey,
                .isSymbolicLinkKey,
                .fileSizeKey,
                .fileAllocatedSizeKey,
                .contentTypeKey,
                .localizedTypeDescriptionKey,
                .creationDateKey,
                .contentModificationDateKey
            ]
            #if os(macOS)
            keys.insert(.tagNamesKey)
            #endif

            let values = try url.resourceValues(forKeys: keys)
            let attrs = try fm.attributesOfItem(atPath: url.path)
            let isDir = values.isDirectory ?? false
            let isSymlink = values.isSymbolicLink ?? false
            let symlinkTarget = isSymlink ? (try? fm.destinationOfSymbolicLink(atPath: url.path)) : nil

            let posix = (attrs[.posixPermissions] as? NSNumber)?.intValue ?? 0
            let owner = attrs[.ownerAccountName] as? String
            let group = attrs[.groupOwnerAccountName] as? String

            var size = Int64(values.fileSize ?? 0)
            var itemCount: Int?
            if isDir && !isSymlink && calculateFolderSize {
                let measured = try Self.computeFolderSizeSync(at: url)
                size = measured.bytes
                itemCount = measured.fileCount
            }

            #if os(macOS)
            let tags = values.tagNames ?? []
            let xattrs = Self.listExtendedAttributes(at: url.path)
            #else
            let tags: [String] = []
            let xattrs: [String] = []
            #endif

            return FileInspection(
                url: url,
                name: url.lastPathComponent,
                isDirectory: isDir,
                isSymlink: isSymlink,
                symlinkTarget: symlinkTarget,
                size: size,
                allocatedSize: values.fileAllocatedSize.map { Int64($0) },
                itemCount: itemCount,
                contentTypeIdentifier: values.contentType?.identifier ?? "public.data",
                kindDescription: values.localizedTypeDescription ?? (isDir ? "Folder" : "File"),
                creationDate: values.creationDate,
                modificationDate: values.contentModificationDate,
                posixPermissions: posix & 0o777,
                ownerName: owner,
                groupName: group,
                tags: tags,
                extendedAttributes: xattrs
            )
        }
        return try await withTaskCancellationHandler {
            try await task.value
        } onCancel: {
            task.cancel()
        }
    }

    package static func folderSize(at url: URL) async throws -> (bytes: Int64, fileCount: Int) {
        let task = Task.detached(priority: .utility) {
            try Self.computeFolderSizeSync(at: url)
        }
        return try await withTaskCancellationHandler {
            try await task.value
        } onCancel: {
            task.cancel()
        }
    }

    private static func computeFolderSizeSync(at url: URL) throws -> (bytes: Int64, fileCount: Int) {
        let fm = FileManager.default
        let keys: [URLResourceKey] = [.isDirectoryKey, .isSymbolicLinkKey, .fileSizeKey]
        var totalBytes: Int64 = 0
        var fileCount = 0

        guard let enumerator = fm.enumerator(
            at: url,
            includingPropertiesForKeys: keys,
            options: []
        ) else {
            return (0, 0)
        }

        while let item = enumerator.nextObject() as? URL {
            try Task.checkCancellation()
            guard let vals = try? item.resourceValues(forKeys: Set(keys)) else { continue }
            if vals.isSymbolicLink == true {
                fileCount += 1
            } else if vals.isDirectory == true {
                continue
            } else {
                fileCount += 1
                totalBytes += Int64(vals.fileSize ?? 0)
            }
        }
        return (totalBytes, fileCount)
    }

    package static func sha256(for url: URL) async throws -> String {
        let task = Task.detached(priority: .userInitiated) {
            let handle = try FileHandle(forReadingFrom: url)
            defer { try? handle.close() }

            var sha = SHA256()
            let chunkSize = 1024 * 1024

            while true {
                try Task.checkCancellation()
                let chunk = try handle.read(upToCount: chunkSize)
                guard let chunk, !chunk.isEmpty else { break }
                sha.update(data: chunk)
            }

            return sha.finalize().map { String(format: "%02x", $0) }.joined()
        }
        return try await withTaskCancellationHandler {
            try await task.value
        } onCancel: {
            task.cancel()
        }
    }

    package static func computeHashes(for url: URL) async throws -> (sha256: String, md5: String) {
        let task = Task.detached(priority: .userInitiated) {
            let handle = try FileHandle(forReadingFrom: url)
            defer { try? handle.close() }

            var sha = SHA256()
            var md5 = Insecure.MD5()
            let chunkSize = 1024 * 1024

            while true {
                try Task.checkCancellation()
                let chunk = try handle.read(upToCount: chunkSize)
                guard let chunk, !chunk.isEmpty else { break }
                sha.update(data: chunk)
                md5.update(data: chunk)
            }

            let shaHex = sha.finalize().map { String(format: "%02x", $0) }.joined()
            let md5Hex = md5.finalize().map { String(format: "%02x", $0) }.joined()
            return (shaHex, md5Hex)
        }
        return try await withTaskCancellationHandler {
            try await task.value
        } onCancel: {
            task.cancel()
        }
    }

    package static func setPermissions(_ mode: Int, on url: URL) throws {
        let clamped = mode & 0o777
        try FileManager.default.setAttributes(
            [.posixPermissions: NSNumber(value: clamped)],
            ofItemAtPath: url.path
        )
    }

    #if os(macOS)
    private static func listExtendedAttributes(at path: String) -> [String] {
        let size = listxattr(path, nil, 0, XATTR_NOFOLLOW)
        guard size > 0 else { return [] }
        var buffer = [CChar](repeating: 0, count: size)
        let read = listxattr(path, &buffer, size, XATTR_NOFOLLOW)
        guard read > 0 else { return [] }
        return buffer.prefix(read).split(separator: 0).compactMap { slice in
            let bytes = slice.map { UInt8(bitPattern: $0) }
            return String(bytes: bytes, encoding: .utf8)
        }.sorted()
    }
    #endif
}
