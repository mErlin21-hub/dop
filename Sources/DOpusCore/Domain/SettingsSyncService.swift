import Foundation
import OSLog

// MARK: - Synced settings snapshot

/// A snapshot of all user-configurable settings that should roam across machines.
/// Machine-specific state (last-visited pane paths, sort orders per pane) is
/// intentionally excluded — those stay local.
package struct SyncedSettings: Codable {
    package var showFavorites: Bool = true
    package var foldersFirst: Bool = true
    package var showHiddenFiles: Bool = false
    package var showGitStatus: Bool = true
    package var fileIconStyle: String = "sfSymbols"
    package var showMenuBarExtra: Bool = false
    package var showOperationLog: Bool = true
    package var showSystemStatusFooter: Bool = true
    package var showSelectedSummary: Bool = true
    package var showCommandBar: Bool = false
    package var defaultConflictPolicy: String = ConflictPolicy.ask.rawValue
    package var confirmMoveToTrash: Bool = true
    package var verifyCopyChecksum: Bool = false
    package var sequentialTransfers: Bool = false
    package var transferSpeedLimitMBps: Int = 0
    package var enableDebugOnLaunch: Bool = false
    package var buttonBarRows: Int = 4
    package var favorites: [Favorite] = []
    package var buttonBarSlots: [[ButtonSlot]] = []
    package var shellVariables: [String: String] = [:]
    package var fileTypeRules: [FileTypeRule] = []
    package var keyBindingsData: Data? = nil
    package var tableColumnCustomizationData: Data? = nil
}

extension SyncedSettings {
    package init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        showFavorites                = try container.decodeIfPresent(Bool.self, forKey: .showFavorites) ?? true
        foldersFirst                 = try container.decodeIfPresent(Bool.self, forKey: .foldersFirst) ?? true
        showHiddenFiles              = try container.decodeIfPresent(Bool.self, forKey: .showHiddenFiles) ?? false
        showGitStatus                = try container.decodeIfPresent(Bool.self, forKey: .showGitStatus) ?? true
        fileIconStyle                = try container.decodeIfPresent(String.self, forKey: .fileIconStyle) ?? "sfSymbols"
        showMenuBarExtra             = try container.decodeIfPresent(Bool.self, forKey: .showMenuBarExtra) ?? false
        showOperationLog             = try container.decodeIfPresent(Bool.self, forKey: .showOperationLog) ?? true
        showSystemStatusFooter       = try container.decodeIfPresent(Bool.self, forKey: .showSystemStatusFooter) ?? true
        showSelectedSummary          = try container.decodeIfPresent(Bool.self, forKey: .showSelectedSummary) ?? true
        showCommandBar               = try container.decodeIfPresent(Bool.self, forKey: .showCommandBar) ?? false
        defaultConflictPolicy        = try container.decodeIfPresent(String.self, forKey: .defaultConflictPolicy) ?? ConflictPolicy.ask.rawValue
        confirmMoveToTrash           = try container.decodeIfPresent(Bool.self, forKey: .confirmMoveToTrash) ?? true
        verifyCopyChecksum           = try container.decodeIfPresent(Bool.self, forKey: .verifyCopyChecksum) ?? false
        sequentialTransfers          = try container.decodeIfPresent(Bool.self, forKey: .sequentialTransfers) ?? false
        transferSpeedLimitMBps       = try container.decodeIfPresent(Int.self, forKey: .transferSpeedLimitMBps) ?? 0
        enableDebugOnLaunch          = try container.decodeIfPresent(Bool.self, forKey: .enableDebugOnLaunch) ?? false
        buttonBarRows                = try container.decodeIfPresent(Int.self, forKey: .buttonBarRows) ?? 4
        favorites                    = try container.decodeIfPresent([Favorite].self, forKey: .favorites) ?? []
        buttonBarSlots               = try container.decodeIfPresent([[ButtonSlot]].self, forKey: .buttonBarSlots) ?? []
        shellVariables               = try container.decodeIfPresent([String: String].self, forKey: .shellVariables) ?? [:]
        fileTypeRules                = try container.decodeIfPresent([FileTypeRule].self, forKey: .fileTypeRules) ?? []
        keyBindingsData              = try container.decodeIfPresent(Data.self, forKey: .keyBindingsData)
        tableColumnCustomizationData = try container.decodeIfPresent(Data.self, forKey: .tableColumnCustomizationData)
    }
}

package extension SyncedSettings {
    static func fromDefaults(_ ud: UserDefaults = .standard) -> SyncedSettings {
        let favData = ud.data(forKey: "settings.favorites") ?? Data()
        let favs    = (try? JSONDecoder().decode([Favorite].self, from: favData)) ?? []
        let shellVars = ud.data(forKey: "settings.shellVariables")
            .flatMap { try? JSONDecoder().decode([String: String].self, from: $0) } ?? [:]
        let fileRules = ud.data(forKey: "settings.fileTypeRules")
            .flatMap { try? JSONDecoder().decode([FileTypeRule].self, from: $0) } ?? []
        return SyncedSettings(
            showFavorites:                ud.object(forKey: "settings.showFavorites")          as? Bool   ?? true,
            foldersFirst:                 ud.object(forKey: "settings.foldersFirst")           as? Bool   ?? true,
            showHiddenFiles:              ud.object(forKey: "settings.showHiddenFiles")        as? Bool   ?? false,
            showGitStatus:                ud.object(forKey: "settings.showGitStatus")          as? Bool   ?? true,
            fileIconStyle:                ud.string(forKey:  "settings.fileIconStyle")                    ?? "sfSymbols",
            showMenuBarExtra:             ud.object(forKey: "settings.showMenuBarExtra")       as? Bool   ?? false,
            showOperationLog:             ud.object(forKey: "settings.showOperationLog")       as? Bool   ?? true,
            showSystemStatusFooter:       ud.object(forKey: "settings.showSystemStatusFooter") as? Bool   ?? true,
            showSelectedSummary:          ud.object(forKey: "settings.showSelectedSummary")    as? Bool   ?? true,
            showCommandBar:               ud.object(forKey: "settings.showCommandBar")         as? Bool   ?? false,
            defaultConflictPolicy:        ud.string(forKey:  "settings.defaultConflictPolicy")            ?? ConflictPolicy.ask.rawValue,
            confirmMoveToTrash:           ud.object(forKey: "settings.confirmMoveToTrash")     as? Bool   ?? true,
            verifyCopyChecksum:           ud.object(forKey: "settings.verifyCopyChecksum")     as? Bool   ?? false,
            sequentialTransfers:          ud.object(forKey: "settings.sequentialTransfers")    as? Bool   ?? false,
            transferSpeedLimitMBps:       ud.object(forKey: "settings.transferSpeedLimitMBps") as? Int    ?? 0,
            enableDebugOnLaunch:          ud.object(forKey: "settings.enableDebugOnLaunch")    as? Bool   ?? false,
            buttonBarRows:                ud.object(forKey: "settings.buttonBarRows")          as? Int    ?? 4,
            favorites:                    favs,
            buttonBarSlots:               (ud.data(forKey: "settings.buttonBarSlots")
                                              .flatMap { try? JSONDecoder().decode([[ButtonSlot]].self, from: $0) }) ?? [],
            shellVariables:               shellVars,
            fileTypeRules:                fileRules,
            keyBindingsData:              ud.data(forKey: "settings.keyBindings"),
            tableColumnCustomizationData: ud.data(forKey: "settings.tableColumnCustomization")
        )
    }

    func applyToDefaults(_ ud: UserDefaults = .standard) {
        ud.set(showFavorites,          forKey: "settings.showFavorites")
        ud.set(foldersFirst,           forKey: "settings.foldersFirst")
        ud.set(showHiddenFiles,        forKey: "settings.showHiddenFiles")
        ud.set(showGitStatus,          forKey: "settings.showGitStatus")
        ud.set(fileIconStyle,          forKey: "settings.fileIconStyle")
        ud.set(showMenuBarExtra,       forKey: "settings.showMenuBarExtra")
        ud.set(showOperationLog,       forKey: "settings.showOperationLog")
        ud.set(showSystemStatusFooter, forKey: "settings.showSystemStatusFooter")
        ud.set(showSelectedSummary,    forKey: "settings.showSelectedSummary")
        ud.set(showCommandBar,         forKey: "settings.showCommandBar")
        ud.set(defaultConflictPolicy,  forKey: "settings.defaultConflictPolicy")
        ud.set(confirmMoveToTrash,     forKey: "settings.confirmMoveToTrash")
        ud.set(verifyCopyChecksum,     forKey: "settings.verifyCopyChecksum")
        ud.set(sequentialTransfers,    forKey: "settings.sequentialTransfers")
        ud.set(transferSpeedLimitMBps, forKey: "settings.transferSpeedLimitMBps")
        ud.set(enableDebugOnLaunch,    forKey: "settings.enableDebugOnLaunch")
        ud.set(buttonBarRows,          forKey: "settings.buttonBarRows")
        if let data = try? JSONEncoder().encode(favorites) {
            ud.set(data, forKey: "settings.favorites")
        }
        if !buttonBarSlots.isEmpty,
           let data = try? JSONEncoder().encode(buttonBarSlots) {
            ud.set(data, forKey: "settings.buttonBarSlots")
        }
        if let data = try? JSONEncoder().encode(shellVariables) {
            ud.set(data, forKey: "settings.shellVariables")
        }
        if let data = try? JSONEncoder().encode(fileTypeRules) {
            ud.set(data, forKey: "settings.fileTypeRules")
        }
        if let keyBindingsData {
            ud.set(keyBindingsData, forKey: "settings.keyBindings")
        } else {
            ud.removeObject(forKey: "settings.keyBindings")
        }
        if let tableColumnCustomizationData {
            ud.set(tableColumnCustomizationData, forKey: "settings.tableColumnCustomization")
        } else {
            ud.removeObject(forKey: "settings.tableColumnCustomization")
        }
    }
}

// MARK: - Notification

package extension Notification.Name {
    /// Posted on the main thread after cloud settings have been imported into UserDefaults.
    /// Observers (e.g. FavoritesStore) should reload their state when this fires.
    static let dopusCloudSettingsDidChange = Notification.Name("dopus.cloudSettingsDidChange")
}

// MARK: - Sync service

/// Syncs settings to/from an iCloud Drive JSON file so preferences propagate
/// across machines automatically — no special entitlements required.
///
/// **File location:**
///   `~/Library/Mobile Documents/com~apple~CloudDocs/DOpus/dopus-settings.json`
///
/// macOS's iCloud daemon (`bird`) handles upload and download transparently.
/// The service:
///   1. Imports from the cloud file on launch if it is newer than the last import.
///   2. Exports to the cloud file whenever any relevant UserDefaults key changes.
///   3. Watches the cloud directory for changes pushed from other machines.
@MainActor
package final class SettingsSyncService {
    package static let shared = SettingsSyncService()

    private let defaults = UserDefaults.standard
    private var watchSource: (any DispatchSourceFileSystemObject)?
    private var notificationObserver: (any NSObjectProtocol)?
    private var exportDebounceTask: Task<Void, Never>?
    private var importDebounceTask: Task<Void, Never>?
    private var lastSyncedPayload: Data?
    /// Prevents an import from immediately triggering a re-export back to cloud.
    private var isApplyingCloudChanges = false

    private init() {}

    // MARK: - Public API

    package func startSync() {
        stopSync()
        guard !DOpusSandbox.isICloudSyncDisabled else {
            Logger.sync.info("iCloud settings sync disabled in sandbox mode")
            return
        }
        guard cloudURL != nil else {
            Logger.sync.warning("iCloud Drive not available — settings sync disabled")
            return
        }
        ensureCloudDirectory()
        Logger.sync.info("starting iCloud settings sync")
        importFromCloudIfNewer()
        startWatchingCloudDir()

        notificationObserver = NotificationCenter.default.addObserver(
            forName: UserDefaults.didChangeNotification,
            object: defaults,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.scheduleExportToCloud()
            }
        }
    }

    package func stopSync() {
        exportDebounceTask?.cancel()
        exportDebounceTask = nil
        importDebounceTask?.cancel()
        importDebounceTask = nil
        watchSource?.cancel()
        watchSource = nil
        if let obs = notificationObserver {
            NotificationCenter.default.removeObserver(obs)
            notificationObserver = nil
        }
    }

    private func scheduleExportToCloud() {
        guard !isApplyingCloudChanges else { return }
        exportDebounceTask?.cancel()
        exportDebounceTask = Task { @MainActor [weak self] in
            do {
                try await Task.sleep(for: .milliseconds(300))
            } catch {
                return
            }
            guard !Task.isCancelled else { return }
            self?.exportToCloud()
        }
    }

    private func encodeSnapshot(_ snapshot: SyncedSettings) -> Data? {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return try? encoder.encode(snapshot)
    }

    // MARK: - Export

    package func exportToCloud() {
        guard !isApplyingCloudChanges, let url = cloudURL else { return }
        ensureCloudDirectory()
        let snapshot = SyncedSettings.fromDefaults(defaults)
        guard let output = encodeSnapshot(snapshot) else { return }
        guard output != lastSyncedPayload else { return }
        do {
            try output.write(to: url, options: .atomic)
            lastSyncedPayload = output
            if let writtenMod = (try? url.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate {
                isApplyingCloudChanges = true
                defaults.set(writtenMod, forKey: "_dopus.lastCloudImport")
                isApplyingCloudChanges = false
            }
            Logger.sync.info("exported settings → \(url.lastPathComponent, privacy: .public)")
        } catch {
            Logger.sync.error("export failed: \(error.localizedDescription, privacy: .public)")
        }
    }

    // MARK: - Import

    package func importFromCloudIfNewer() {
        guard let url = cloudURL,
              let cloudData = try? Data(contentsOf: url),
              let snapshot = try? JSONDecoder().decode(SyncedSettings.self, from: cloudData)
        else { return }

        if let normalized = encodeSnapshot(snapshot), normalized == lastSyncedPayload {
            return
        }

        let cloudMod  = (try? url.resourceValues(forKeys: [.contentModificationDateKey]))?
                            .contentModificationDate ?? .distantPast
        let lastImport = defaults.object(forKey: "_dopus.lastCloudImport") as? Date ?? .distantPast
        guard cloudMod > lastImport else {
            lastSyncedPayload = encodeSnapshot(snapshot)
            Logger.sync.info("skipped import — local settings are current")
            return
        }

        Logger.sync.info("importing settings from cloud (modified \(cloudMod, privacy: .public))")

        isApplyingCloudChanges = true
        lastSyncedPayload = encodeSnapshot(snapshot)
        snapshot.applyToDefaults(defaults)
        defaults.set(cloudMod, forKey: "_dopus.lastCloudImport")
        NotificationCenter.default.post(name: .dopusCloudSettingsDidChange, object: nil)
        isApplyingCloudChanges = false
    }

    // MARK: - Cloud file URL

    /// Returns the URL of the settings file inside iCloud Drive, or nil if
    /// iCloud Drive is not available (or on non-macOS platforms).
    package var cloudURL: URL? {
        #if os(macOS)
        let fm          = FileManager.default
        let iCloudDrive = fm.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Mobile Documents/com~apple~CloudDocs")
        guard fm.fileExists(atPath: iCloudDrive.path) else { return nil }
        return iCloudDrive
            .appendingPathComponent("DOpus")
            .appendingPathComponent("dopus-settings.json")
        #else
        return nil
        #endif
    }

    private func ensureCloudDirectory() {
        guard let url = cloudURL else { return }
        try? FileManager.default.createDirectory(
            at: url.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
    }

    // MARK: - File watcher

    private func startWatchingCloudDir() {
        guard let dir = cloudURL?.deletingLastPathComponent() else { return }
        let fd = open(dir.path, O_EVTONLY)
        guard fd >= 0 else {
            Logger.sync.error("could not open iCloud dir for watching: \(dir.path, privacy: .public)")
            return
        }
        Logger.sync.info("watching iCloud dir: \(dir.path, privacy: .public)")

        let source = DispatchSource.makeFileSystemObjectSource(
            fileDescriptor: fd,
            eventMask: [.write, .delete, .rename],
            queue: .main
        )
        source.setEventHandler { [weak self] in
            Task { @MainActor [weak self] in
                guard let self, let src = self.watchSource, !src.isCancelled else { return }
                self.importDebounceTask?.cancel()
                self.importDebounceTask = Task { @MainActor [weak self] in
                    do {
                        try await Task.sleep(for: .milliseconds(400))
                    } catch {
                        return
                    }
                    guard !Task.isCancelled else { return }
                    self?.importFromCloudIfNewer()
                }
            }
        }
        source.setCancelHandler { close(fd) }
        source.resume()
        watchSource = source
    }
}
