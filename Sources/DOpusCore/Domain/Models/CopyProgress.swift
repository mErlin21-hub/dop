import Foundation

package struct CopyProgress: Sendable {
    package let completedItems: Int
    package let totalItems: Int
    package let currentName: String
    package let mode: TransferMode
    package let action: String
    package let completedBytes: Int64
    package let totalBytes: Int64

    package init(
        completedItems: Int,
        totalItems: Int,
        currentName: String,
        mode: TransferMode,
        action: String,
        completedBytes: Int64 = 0,
        totalBytes: Int64 = 0
    ) {
        self.completedItems = completedItems
        self.totalItems = totalItems
        self.currentName = currentName
        self.mode = mode
        self.action = action
        self.completedBytes = completedBytes
        self.totalBytes = totalBytes
    }

    package var fraction: Double {
        if totalBytes > 0 {
            return min(1.0, max(0.0, Double(completedBytes) / Double(totalBytes)))
        }
        guard totalItems > 0 else { return 0 }
        return min(1.0, max(0.0, Double(completedItems) / Double(totalItems)))
    }
}
