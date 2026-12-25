import Foundation

/// Represents a single file or shell operation tracked in the OperationsQueue.
package struct FileOperation: Identifiable, Sendable {

    package enum Kind: Sendable {
        case copy
        case move
        case trash
        case delete
        case rename
        case newFolder
        case shell(String)   // expanded command line

        package var label: String {
            switch self {
            case .copy:              return "Copy"
            case .move:              return "Move"
            case .trash:             return "Trash"
            case .delete:            return "Delete"
            case .rename:            return "Rename"
            case .newFolder:         return "New Folder"
            case .shell(let cmd):    return cmd
            }
        }

        package var icon: String {
            switch self {
            case .copy:      return "doc.on.doc"
            case .move:      return "arrow.right.doc.on.clipboard"
            case .trash:     return "trash"
            case .delete:    return "xmark.bin"
            case .rename:    return "pencil"
            case .newFolder: return "folder.badge.plus"
            case .shell:     return "terminal"
            }
        }
    }

    package enum State: Sendable {
        case queued
        case running
        case completed
        case failed(String)
        case cancelled

        package var isTerminal: Bool {
            switch self {
            case .completed, .failed, .cancelled: return true
            default: return false
            }
        }

        package var label: String {
            switch self {
            case .queued:        return "Queued"
            case .running:       return "Running"
            case .completed:     return "Completed"
            case .failed(let e): return "Failed: \(e)"
            case .cancelled:     return "Cancelled"
            }
        }
    }

    package let id: UUID
    package let kind: Kind
    package let description: String      // e.g. "3 items → /Volumes/Backup"
    package var state: State
    package var progress: Double?        // nil = indeterminate; 0.0–1.0 otherwise
    package var currentItem: String      // file currently being processed
    package var completedItems: Int
    package var totalItems: Int
    package var completedBytes: Int64
    package var totalBytes: Int64
    package var output: [String]         // stdout/stderr lines for shell commands
    package var startedAt: Date?
    package var completedAt: Date?

    package init(kind: Kind, description: String) {
        self.id = UUID()
        self.kind = kind
        self.description = description
        self.state = .queued
        self.progress = nil
        self.currentItem = ""
        self.completedItems = 0
        self.totalItems = 0
        self.completedBytes = 0
        self.totalBytes = 0
        self.output = []
        self.startedAt = nil
        self.completedAt = nil
    }
}
