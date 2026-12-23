import Foundation
import OSLog

// MARK: - Synced settings snapshot

/// A snapshot of all user-configurable settings that should roam across machines.
/// Machine-specific state (last-visited pane paths, sort orders per pane) is
/// intentionally excluded — those stay local.
package struct SyncedSettings: Codable {
    package var showFavorites: Bool = true
    package var foldersFirst: Bool = true
    package var showOperationLog: Bool = true
    package var showSystemStatusFooter: Bool = true
    package var showSelectedSummary: Bool = true
    package var defaultConflictPolicy: String = ConflictPolicy.ask.rawValue
    package var confirmMoveToTrash: Bool = true
    package var enableDebugOnLaunch: Bool = false
    package var buttonBarRows: Int = 4
    package var favorites: [Favorite] = []
    package var buttonBarSlots: [[ButtonSlot]] = []
    package var shellVariables: [String: String] = [:]
    package var fileTypeRules: [FileTypeRule] = []
}

extension SyncedSettings {
    package init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        showFavorites          = try container.decodeIfPresent(Bool.self, forKey: .showFavorites) ?? true
        foldersFirst           = try container.decodeIfPresent(Bool.self, forKey: .foldersFirst) ?? true
        showOperationLog       = try container.decodeIfPresent(Bool.self, forKey: .showOperationLog) ?? true
        showSystemStatusFooter = try container.decodeIfPresent(Bool.self, forKey: .showSystemStatusFooter) ?? true
        showSelectedSummary    = try container.decodeIfPresent(Bool.self, forKey: .showSelectedSummary) ?? true
        defaultConflictPolicy  = try container.decodeIfPresent(String.self, forKey: .defaultConflictPolicy) ?? ConflictPolicy.ask.rawValue
        confirmMoveToTrash     = try container.decodeIfPresent(Bool.self, forKey: .confirmMoveToTrash) ?? true
        enableDebugOnLaunch    = try container.decodeIfPresent(Bool.self, forKey: .enableDebugOnLaunch) ?? false
        buttonBarRows          = try container.decodeIfPresent(Int.self, forKey: .buttonBarRows) ?? 4
        favorites              = try container.decodeIfPresent([Favorite].self, forKey: .favorites) ?? []
        buttonBarSlots         = try container.decodeIfPresent([[ButtonSlot]].self, forKey: .buttonBarSlots) ?? []
        shellVariables         = try container.decodeIfPresent([String: String].self, forKey: .shellVariables) ?? [:]
        fileTypeRules          = try container.decodeIfPresent([FileTypeRule].self, forKey: .fileTypeRules) ?? []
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
            showFavorites:          ud.object(forKey: "settings.showFavorites")          as? Bool   ?? true,
            foldersFirst:           ud.object(forKey: "settings.foldersFirst")           as? Bool   ?? true,
            showOperationLog:       ud.object(forKey: "settings.showOperationLog")       as? Bool   ?? true,
            showSystemStatusFooter: ud.object(forKey: "settings.showSystemStatusFooter") as? Bool   ?? true,
            showSelectedSummary:    ud.object(forKey: "settings.showSelectedSummary")    as? Bool   ?? true,
            defaultConflictPolicy:  ud.string(forKey:  "settings.defaultConflictPolicy")            ?? ConflictPolicy.ask.rawValue,
            confirmMoveToTrash:     ud.object(forKey: "settings.confirmMoveToTrash")     as? Bool   ?? true,
            enableDebugOnLaunch:    ud.object(forKey: "settings.enableDebugOnLaunch")    as? Bool   ?? false,
            buttonBarRows:          ud.object(forKey: "settings.buttonBarRows")          as? Int    ?? 4,
            favorites:              favs,
            buttonBarSlots:         (ud.data(forKey: "settings.buttonBarSlots")
                                        .flatMap { try? JSONDecoder().decode([[ButtonSlot]].self, from: $0) }) ?? [],
            shellVariables:         shellVars,
            fileTypeRules:          fileRules
        )
    }

    func applyToDefaults(_ ud: UserDefaults = .standard) {
        ud.set(showFavorites,          forKey: "settings.showFavorites")
        ud.set(foldersFirst,           forKey: "settings.foldersFirst")
        ud.set(showOperationLog,       forKey: "settings.showOperationLog")
        ud.set(showSystemStatusFooter, forKey: "settings.showSystemStatusFooter")
        ud.set(showSelectedSummary,    forKey: "settings.showSelectedSummary")
        ud.set(defaultConflictPolicy,  forKey: "settings.defaultConflictPolicy")
        ud.set(confirmMoveToTrash,     forKey: "settings.confirmMoveToTrash")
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
    /// Prevents an import from immediately triggering a re-export back to cloud.
    private var isApplyingCloudChanges = false

    private init() {}

    // MARK: - Public API

    package func startSync() {
        if cloudURL == nil {
            Logger.sync.warning("iCloud Drive not available — settings sync disabled")
        } else {
            ensureCloudDirectory()
            Logger.sync.info("starting iCloud settings sync")
        }
        importFromCloudIfNewer()
        startWatchingCloudDir()

        notificationObserver = NotificationCenter.default.addObserver(
            forName: UserDefaults.didChangeNotification,
            object: defaults,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in self?.exportToCloud() }
        }
    }

    package func stopSync() {
        watchSource?.cancel()
        watchSource = nil
        if let obs = notificationObserver {
            NotificationCenter.default.removeObserver(obs)
            notificationObserver = nil
        }
    }

    // MARK: - Export

    package func exportToCloud() {
        guard !isApplyingCloudChanges, let url = cloudURL else { return }
        ensureCloudDirectory()
        let snapshot = SyncedSettings.fromDefaults(defaults)
        guard let data = try? JSONEncoder().encode(snapshot) else { return }
        // Write as pretty-printed JSON so it's human-readable in iCloud Drive.
        let output: Data
        if let obj = try? JSONSerialization.jsonObject(with: data),
           let pretty = try? JSONSerialization.data(withJSONObject: obj, options: .prettyPrinted) {
            output = pretty
        } else {
            output = data
        }
        do {
            try output.write(to: url, options: .atomic)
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

        let cloudMod  = (try? url.resourceValues(forKeys: [.contentModificationDateKey]))?
                            .contentModificationDate ?? .distantPast
        let lastImport = defaults.object(forKey: "_dopus.lastCloudImport") as? Date ?? .distantPast
        guard cloudMod > lastImport else {
            Logger.sync.info("skipped import — local settings are current")
            return
        }

        Logger.sync.info("importing settings from cloud (modified \(cloudMod, privacy: .public))")

        isApplyingCloudChanges = true
        snapshot.applyToDefaults(defaults)
        defaults.set(Date(), forKey: "_dopus.lastCloudImport")
        NotificationCenter.default.post(name: .dopusCloudSettingsDidChange, object: nil)
        // Reset the guard after all synchronous run-loop work triggered by the
        // set() calls above has completed.
        Task { [weak self] in self?.isApplyingCloudChanges = false }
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
            Logger.sync.info("iCloud dir changed — checking for updated settings")
            Task { @MainActor in self?.importFromCloudIfNewer() }
        }
        source.setCancelHandler { close(fd) }
        source.resume()
        watchSource = source
    }
}
