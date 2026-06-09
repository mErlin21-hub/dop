import Foundation

package struct CopyProgress: Sendable {
    package let completedItems: Int
    package let totalItems: Int
    package let currentName: String
    package let mode: TransferMode
    package let action: String

    package var fraction: Double {
        guard totalItems > 0 else { return 0 }
        return Double(completedItems) / Double(totalItems)
    }
}
