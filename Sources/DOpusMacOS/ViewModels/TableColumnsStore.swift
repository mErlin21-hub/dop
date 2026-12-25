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
    private let legacyUdKey = "settings.tableColumnCustomization"
    private let leftUdKey = "settings.tableColumnCustomization.left"
    private let rightUdKey = "settings.tableColumnCustomization.right"
    private var leftSaveTask: Task<Void, Never>?
    private var rightSaveTask: Task<Void, Never>?
    private var lastSavedLeftData: Data?
    private var lastSavedRightData: Data?
    nonisolated(unsafe) private var cloudObserver: (any NSObjectProtocol)?

    @Published var leftCustomization: TableColumnCustomization<FileEntry> {
        didSet {
            guard !isBulkUpdating else { return }
            scheduleSave(isLeft: true)
        }
    }
    @Published var rightCustomization: TableColumnCustomization<FileEntry> {
        didSet {
            guard !isBulkUpdating else { return }
            scheduleSave(isLeft: false)
        }
    }
    private var isBulkUpdating = false

    init(userDefaults: UserDefaults = .standard) {
        self.userDefaults = userDefaults
        let legacyData = userDefaults.data(forKey: legacyUdKey)
        let leftData = userDefaults.data(forKey: leftUdKey) ?? legacyData
        let rightData = userDefaults.data(forKey: rightUdKey) ?? legacyData
        self.lastSavedLeftData = leftData
        self.lastSavedRightData = rightData
        if let data = leftData,
           let decoded = try? JSONDecoder().decode(TableColumnCustomization<FileEntry>.self, from: data) {
            self.leftCustomization = decoded
        } else {
            self.leftCustomization = TableColumnCustomization<FileEntry>()
        }
        if let data = rightData,
           let decoded = try? JSONDecoder().decode(TableColumnCustomization<FileEntry>.self, from: data) {
            self.rightCustomization = decoded
        } else {
            self.rightCustomization = TableColumnCustomization<FileEntry>()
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
        switch leftCustomization[visibility: column.rawValue] {
        case .visible:   return true
        case .hidden:    return false
        case .automatic: return column.defaultVisible
        @unknown default: return column.defaultVisible
        }
    }

    func setVisible(_ visible: Bool, for column: ColumnID) {
        guard column.canHide else { return }
        let visibility: Visibility = visible ? .visible : .hidden
        isBulkUpdating = true
        leftCustomization[visibility: column.rawValue] = visibility
        rightCustomization[visibility: column.rawValue] = visibility
        isBulkUpdating = false
        scheduleSave(isLeft: true)
        scheduleSave(isLeft: false)
    }

    func resetToDefaults() {
        isBulkUpdating = true
        leftCustomization = TableColumnCustomization<FileEntry>()
        rightCustomization = TableColumnCustomization<FileEntry>()
        isBulkUpdating = false
        scheduleSave(isLeft: true)
        scheduleSave(isLeft: false)
    }

    private func reload() {
        isBulkUpdating = true
        defer { isBulkUpdating = false }
        let legacyData = userDefaults.data(forKey: legacyUdKey)
        let leftData = userDefaults.data(forKey: leftUdKey) ?? legacyData
        let rightData = userDefaults.data(forKey: rightUdKey) ?? legacyData
        lastSavedLeftData = leftData
        lastSavedRightData = rightData
        if let data = leftData,
           let decoded = try? JSONDecoder().decode(TableColumnCustomization<FileEntry>.self, from: data) {
            leftCustomization = decoded
        } else {
            leftCustomization = TableColumnCustomization<FileEntry>()
        }
        if let data = rightData,
           let decoded = try? JSONDecoder().decode(TableColumnCustomization<FileEntry>.self, from: data) {
            rightCustomization = decoded
        } else {
            rightCustomization = TableColumnCustomization<FileEntry>()
        }
    }

    private func scheduleSave(isLeft: Bool) {
        if isLeft {
            leftSaveTask?.cancel()
            leftSaveTask = Task { @MainActor [weak self] in
                do { try await Task.sleep(for: .milliseconds(300)) } catch { return }
                guard !Task.isCancelled, let self else { return }
                self.save(self.leftCustomization, key: self.leftUdKey, isLeft: true)
            }
        } else {
            rightSaveTask?.cancel()
            rightSaveTask = Task { @MainActor [weak self] in
                do { try await Task.sleep(for: .milliseconds(300)) } catch { return }
                guard !Task.isCancelled, let self else { return }
                self.save(self.rightCustomization, key: self.rightUdKey, isLeft: false)
            }
        }
    }

    private func save(_ snapshot: TableColumnCustomization<FileEntry>, key: String, isLeft: Bool) {
        guard !DOpusSandbox.isEnabled else { return }
        guard let data = try? JSONEncoder().encode(snapshot) else { return }
        if isLeft {
            guard data != lastSavedLeftData else { return }
            lastSavedLeftData = data
            userDefaults.set(data, forKey: key)
            userDefaults.set(data, forKey: legacyUdKey)
        } else {
            guard data != lastSavedRightData else { return }
            lastSavedRightData = data
            userDefaults.set(data, forKey: key)
        }
    }
}
