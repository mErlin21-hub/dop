import Foundation

package enum TransferMode: String, CaseIterable, Sendable {
    case copy
    case move

    package var label: String {
        switch self {
        case .copy: return "Copy"
        case .move: return "Move"
        }
    }
}

package enum ConflictPolicy: String, CaseIterable, Sendable {
    case ask
    case overwrite
    case skip
    case rename

    package var label: String {
        switch self {
        case .ask: return "Ask"
        case .overwrite: return "Overwrite"
        case .skip: return "Skip"
        case .rename: return "Rename"
        }
    }
}
