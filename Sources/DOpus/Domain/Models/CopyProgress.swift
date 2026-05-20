import Foundation

struct CopyProgress: Sendable {
    let completedItems: Int
    let totalItems: Int
    let currentName: String

    var fraction: Double {
        guard totalItems > 0 else { return 0 }
        return Double(completedItems) / Double(totalItems)
    }
}
