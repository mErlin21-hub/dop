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
    package let contentType: UTType
    package let isParentNavigation: Bool
    package var gitStatus: GitStatus? = nil

    package var id: String { isParentNavigation ? Self.parentNavigationID : url.path }
    package var name: String { isParentNavigation ? ".." : url.lastPathComponent }

    package var kindText: String {
        if isParentNavigation { return "Parent Folder" }
        if isDirectory { return "Folder" }
        let ext = url.pathExtension
        return ext.isEmpty ? "File" : ext.uppercased() + " File"
    }

    package var sizeText: String {
        guard !isDirectory else { return "--" }
        return ByteCountFormatter.string(fromByteCount: size, countStyle: .file)
    }

    package var modifiedText: String {
        guard let modificationDate else { return "--" }
        return Self.dateFormatter.string(from: modificationDate)
    }

    /// Non-optional date for use in sort comparators (nil → .distantPast).
    package var sortableModificationDate: Date { modificationDate ?? .distantPast }

    package init(
        url: URL,
        isDirectory: Bool,
        size: Int64,
        modificationDate: Date?,
        contentType: UTType = .data,
        isParentNavigation: Bool = false
    ) {
        self.url = url
        self.isDirectory = isDirectory
        self.size = size
        self.modificationDate = modificationDate
        self.contentType = contentType
        self.isParentNavigation = isParentNavigation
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
