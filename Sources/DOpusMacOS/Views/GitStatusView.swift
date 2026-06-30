import SwiftUI
import DOpusCore

extension FileEntry {
    /// Computed property to display git status as human-readable text
    var gitStatusText: String {
        guard let status = gitStatus else { return "" }
        switch status {
        case .untracked:
            return "Untracked"
        case .modified:
            return "Modified"
        case .staged:
            return "Staged"
        case .unmodified:
            return ""
        case .conflicted:
            return "Conflict"
        case .ignored:
            return "Ignored"
        case .deleted:
            return "Deleted"
        case .renamed:
            return "Renamed"
        case .typeChanged:
            return "Type Changed"
        }
    }
    
    /// Computed property for git status color
    var gitStatusColor: Color {
        guard let status = gitStatus else { return .clear }
        switch status {
        case .untracked:
            return .orange
        case .modified:
            return .blue
        case .staged:
            return .green
        case .unmodified:
            return .clear
        case .conflicted:
            return .red
        case .ignored:
            return .gray
        case .deleted:
            return .red
        case .renamed:
            return .purple
        case .typeChanged:
            return .teal
        }
    }
    
    /// Computed property for git status icon
    var gitStatusIcon: String {
        guard let status = gitStatus else { return "" }
        switch status {
        case .untracked:
            return "plus.circle"
        case .modified:
            return "pencil.circle"
        case .staged:
            return "checkmark.circle"
        case .unmodified:
            return ""
        case .conflicted:
            return "exclamationmark.triangle.fill"
        case .ignored:
            return "circle.slash"
        case .deleted:
            return "xmark.circle"
        case .renamed:
            return "arrow.right.circle"
        case .typeChanged:
            return "arrow.triangle.swap"
        }
    }
}

/// View modifier to display git status
struct GitStatusBadge: View {
    let entry: FileEntry
    
    var body: some View {
        if let status = entry.gitStatus, status != .unmodified {
            HStack(spacing: 4) {
                Image(systemName: entry.gitStatusIcon)
                    .font(.caption2)
                    .foregroundColor(entry.gitStatusColor)
                Text(entry.gitStatusText)
                    .font(.caption2)
                    .foregroundColor(entry.gitStatusColor)
            }
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(entry.gitStatusColor.opacity(0.1))
            .cornerRadius(4)
        }
    }
}
