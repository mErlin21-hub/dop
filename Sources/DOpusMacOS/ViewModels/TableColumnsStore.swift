import DOpusCore
import Foundation
import SwiftUI

/// Persists SwiftUI `Table` column visibility, order, and widths across launches.
@MainActor
final class TableColumnsStore: ObservableObject {
    static let shared = TableColumnsStore()

    enum ColumnID: String, CaseIterable, Identifiable {
        case name
        case kind
        case size
        case modified
        case git
        case created
        case ext = "extension"
        case permissions
        case drag

        var id: String { rawValue }

        var title: String {
            switch self {
            case .name:        return "Name"
            case .kind:        return "Kind"
            case .size:        return "Size"
            case .modified:    return "Modified"
            case .git:         return "Git"
            case .created:     return "Created"
            case .ext:         return "Extension"
            case .permissions: return "Permissions"
            case .drag:        return "Drag Handle"
            }
        }

        var defaultVisible: Bool {
            switch self {
            case .name, .kind, .size, .modified, .git, .drag:
                return true
            case .created, .ext, .permissions:
                return false
            }
        }

        var canHide: Bool {
            self != .name
        }

        static var toggleable: [ColumnID] {
            [.kind, .size, .modified, .git, .created, .ext, .permissions, .drag]
        }
    }

    private let userDefaults: UserDefaults
    private let udKey = "settings.tableColumnCustomization"

    @Published var customization: TableColumnCustomization<FileEntry> {
        didSet { save() }
    }

    init(userDefaults: UserDefaults = .standard) {
        self.userDefaults = userDefaults
        if let data = userDefaults.data(forKey: udKey),
           let decoded = try? JSONDecoder().decode(TableColumnCustomization<FileEntry>.self, from: data) {
            self.customization = decoded
        } else {
            self.customization = TableColumnCustomization<FileEntry>()
        }
    }

    func isVisible(_ column: ColumnID) -> Bool {
        guard column.canHide else { return true }
        switch customization[visibility: column.rawValue] {
        case .visible:   return true
        case .hidden:    return false
        case .automatic: return column.defaultVisible
        @unknown default: return column.defaultVisible
        }
    }

    func setVisible(_ visible: Bool, for column: ColumnID) {
        guard column.canHide else { return }
        customization[visibility: column.rawValue] = visible ? .visible : .hidden
    }

    func resetToDefaults() {
        customization = TableColumnCustomization<FileEntry>()
    }

    private func save() {
        guard let data = try? JSONEncoder().encode(customization) else { return }
        userDefaults.set(data, forKey: udKey)
    }
}
