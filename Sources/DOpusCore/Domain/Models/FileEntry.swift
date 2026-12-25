import Foundation
import UniformTypeIdentifiers

// MARK: - Git Status

package enum GitStatus: String, Hashable, Sendable {
    case untracked      // new file, not staged
    case modified       // tracked but modified
    case staged         // changes staged for commit
    case unmodified     // tracked and unchanged
    case conflicted     // merge conflict
    case ignored        // in .gitignore
    case deleted        // deleted in working tree
    case renamed        // renamed
    case typeChanged    // type changed (symlink ↔ file)
}

// MARK: - FileEntry

package struct FileEntry: Identifiable, Hashable, Sendable {
    package static let parentNavigationID = "__dopus_parent__"

    package let url: URL
    package let isDirectory: Bool
    package let size: Int64
    package let modificationDate: Date?
    package let creationDate: Date?
    package let posixPermissions: Int?
    package let contentType: UTType
    package let isParentNavigation: Bool
    package let tags: [String]
    package var gitStatus: GitStatus? = nil
    package var calculatedFolderSize: Int64? = nil

    package var id: String { isParentNavigation ? Self.parentNavigationID : url.path }
    package var name: String { isParentNavigation ? ".." : url.lastPathComponent }

    package var kindText: String {
        if isParentNavigation { return "Parent Folder" }
        if isDirectory { return "Folder" }
        let ext = url.pathExtension
        return ext.isEmpty ? "File" : ext.uppercased() + " File"
    }

    package var extensionText: String {
        guard !isDirectory, !isParentNavigation else { return "" }
        return url.pathExtension.lowercased()
    }

    package var effectiveSize: Int64 {
        if isParentNavigation { return -2 }
        if isDirectory { return calculatedFolderSize ?? -1 }
        return size
    }

    package var sizeText: String {
        if isParentNavigation { return "--" }
        if isDirectory {
            guard let calculatedFolderSize else { return "--" }
            return ByteCountFormatter.string(fromByteCount: calculatedFolderSize, countStyle: .file)
        }
        return ByteCountFormatter.string(fromByteCount: size, countStyle: .file)
    }

    package var tagsText: String {
        tags.joined(separator: ", ")
    }

    package var modifiedText: String {
        guard let modificationDate else { return "--" }
        return Self.dateFormatter.string(from: modificationDate)
    }

    package var createdText: String {
        guard let creationDate else { return "--" }
        return Self.dateFormatter.string(from: creationDate)
    }

    package var permissionsText: String {
        guard !isParentNavigation, let mode = posixPermissions else { return "--" }
        let chars: [(Int, Character)] = [
            (0o400, "r"), (0o200, "w"), (0o100, "x"),
            (0o040, "r"), (0o020, "w"), (0o010, "x"),
            (0o004, "r"), (0o002, "w"), (0o001, "x")
        ]
        return String(chars.map { (mode & $0.0) != 0 ? $0.1 : "-" })
    }

    /// Non-optional date for use in sort comparators (nil → .distantPast).
    package var sortableModificationDate: Date { modificationDate ?? .distantPast }
    package var sortableCreationDate: Date { creationDate ?? .distantPast }

    package init(
        url: URL,
        isDirectory: Bool,
        size: Int64,
        modificationDate: Date?,
        contentType: UTType = .data,
        isParentNavigation: Bool = false,
        creationDate: Date? = nil,
        posixPermissions: Int? = nil,
        tags: [String] = []
    ) {
        self.url = url
        self.isDirectory = isDirectory
        self.size = size
        self.modificationDate = modificationDate
        self.creationDate = creationDate
        self.posixPermissions = posixPermissions
        self.contentType = contentType
        self.isParentNavigation = isParentNavigation
        self.tags = tags
    }

    package static func parentEntry(for parentURL: URL) -> FileEntry {
        FileEntry(
            url: parentURL,
            isDirectory: true,
            size: 0,
            modificationDate: nil,
            contentType: .folder,
            isParentNavigation: true
        )
    }

    private static let dateFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateStyle = .short
        formatter.timeStyle = .short
        return formatter
    }()
}
