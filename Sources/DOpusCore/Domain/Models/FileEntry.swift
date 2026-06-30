import Foundation
import UniformTypeIdentifiers

package struct FileEntry: Identifiable, Hashable, Sendable {
    package let url: URL
    package let isDirectory: Bool
    package let size: Int64
    package let modificationDate: Date?
    package let contentType: UTType

    package var id: String { url.path }
    package var name: String { url.lastPathComponent }

    package var kindText: String {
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
        contentType: UTType = .data
    ) {
        self.url = url
        self.isDirectory = isDirectory
        self.size = size
        self.modificationDate = modificationDate
        self.contentType = contentType
    }

    private static let dateFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateStyle = .short
        formatter.timeStyle = .short
        return formatter
    }()
}
