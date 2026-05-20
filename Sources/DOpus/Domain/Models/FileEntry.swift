import Foundation

struct FileEntry: Identifiable, Hashable, Sendable {
    let url: URL
    let isDirectory: Bool
    let size: Int64
    let modificationDate: Date?

    var id: String { url.path }
    var name: String { url.lastPathComponent }

    var kindText: String {
        if isDirectory { return "Folder" }
        let ext = url.pathExtension
        return ext.isEmpty ? "File" : ext.uppercased() + " File"
    }

    var sizeText: String {
        guard !isDirectory else { return "--" }
        return ByteCountFormatter.string(fromByteCount: size, countStyle: .file)
    }

    var modifiedText: String {
        guard let modificationDate else { return "--" }
        return Self.dateFormatter.string(from: modificationDate)
    }

    private static let dateFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateStyle = .short
        formatter.timeStyle = .short
        return formatter
    }()
}
