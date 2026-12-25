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
        case tags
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
            case .tags:        return "Tags"
            case .drag:        return "Drag Handle"
            }
        }

        var defaultVisible: Bool {
            switch self {
            case .name, .kind, .size, .modified, .git, .drag:
                return true
            case .created, .ext, .permissions, .tags:
                return false
            }
        }

        var canHide: Bool {
            self != .name
        }

        static var toggleable: [ColumnID] {
            [.kind, .size, .modified, .git, .created, .ext, .permissions, .tags, .drag]
        }
    }

    private let userDefaults: UserDefaults
    private let udKey = "settings.tableColumnCustomization"
    private var saveDebounceTask: Task<Void, Never>?
    nonisolated(unsafe) private var cloudObserver: (any NSObjectProtocol)?

    @Published var customization: TableColumnCustomization<FileEntry> {
        didSet {
            guard !isReloadingFromCloud else { return }
            scheduleSave()
        }
    }
    private var isReloadingFromCloud = false

    init(userDefaults: UserDefaults = .standard) {
        self.userDefaults = userDefaults
        if let data = userDefaults.data(forKey: udKey),
           let decoded = try? JSONDecoder().decode(TableColumnCustomization<FileEntry>.self, from: data) {
            self.customization = decoded
        } else {
            self.customization = TableColumnCustomization<FileEntry>()
        }
        cloudObserver = NotificationCenter.default.addObserver(
            forName: .dopusCloudSettingsDidChange,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.reload()
            }
        }
    }

    deinit {
        if let obs = cloudObserver {
            NotificationCenter.default.removeObserver(obs)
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

    private func reload() {
        isReloadingFromCloud = true
        defer { isReloadingFromCloud = false }
        if let data = userDefaults.data(forKey: udKey),
           let decoded = try? JSONDecoder().decode(TableColumnCustomization<FileEntry>.self, from: data) {
            customization = decoded
        } else {
            customization = TableColumnCustomization<FileEntry>()
        }
    }

    private func scheduleSave() {
        saveDebounceTask?.cancel()
        saveDebounceTask = Task { @MainActor [weak self] in
            do {
                try await Task.sleep(for: .milliseconds(300))
            } catch {
                return
            }
            guard !Task.isCancelled else { return }
            self?.save()
        }
    }

    private func save() {
        guard let data = try? JSONEncoder().encode(customization) else { return }
        userDefaults.set(data, forKey: udKey)
    }
}
