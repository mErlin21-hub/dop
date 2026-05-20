import Foundation

struct FileEntry: Identifiable, Hashable, Sendable {
    let url: URL
    let isDirectory: Bool
    let size: Int64
    let modificationDate: Date?

    var id: String { url.path }
    var name: String { url.lastPathComponent }
}
