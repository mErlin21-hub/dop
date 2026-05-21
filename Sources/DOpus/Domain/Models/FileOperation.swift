import Foundation

/// Represents a single file or shell operation tracked in the OperationsQueue.
struct FileOperation: Identifiable, Sendable {

    enum Kind: Sendable {
        case copy
        case move
        case trash
        case delete
        case rename
        case newFolder
        case shell(String)   // expanded command line

        var label: String {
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

        var icon: String {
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

    enum State: Sendable {
        case queued
        case running
        case completed
        case failed(String)
        case cancelled

        var isTerminal: Bool {
            switch self {
            case .completed, .failed, .cancelled: return true
            default: return false
            }
        }

        var label: String {
            switch self {
            case .queued:        return "Queued"
            case .running:       return "Running"
            case .completed:     return "Completed"
            case .failed(let e): return "Failed: \(e)"
            case .cancelled:     return "Cancelled"
            }
        }
    }

    let id: UUID
    let kind: Kind
    let description: String      // e.g. "3 items → /Volumes/Backup"
    var state: State
    var progress: Double?        // nil = indeterminate; 0.0–1.0 otherwise
    var currentItem: String      // file currently being processed
    var completedItems: Int
    var totalItems: Int
    var output: [String]         // stdout/stderr lines for shell commands
    var startedAt: Date?
    var completedAt: Date?

    init(kind: Kind, description: String) {
        self.id = UUID()
        self.kind = kind
        self.description = description
        self.state = .queued
        self.progress = nil
        self.currentItem = ""
        self.completedItems = 0
        self.totalItems = 0
        self.output = []
        self.startedAt = nil
        self.completedAt = nil
    }
}
