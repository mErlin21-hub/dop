import Foundation

enum TransferMode: String, CaseIterable, Sendable {
    case copy
    case move

    var label: String {
        switch self {
        case .copy: return "Copy"
        case .move: return "Move"
        }
    }
}

enum ConflictPolicy: String, CaseIterable, Sendable {
    case ask
    case overwrite
    case skip
    case rename

    var label: String {
        switch self {
        case .ask: return "Ask"
        case .overwrite: return "Overwrite"
        case .skip: return "Skip"
        case .rename: return "Rename"
        }
    }
}
