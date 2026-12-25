import AppKit
import DOpusCore
import Foundation
import NetFS
import Network

/// Manages mounted network share listing, Bonjour LAN server discovery,
/// recent server history, and native `NetFS` mounting for the Network Browser popover.
@MainActor
final class NetworkBrowserViewModel: ObservableObject {
    struct MountedNetworkShare: Identifiable, Hashable {
        let id: String
        let name: String
        let url: URL
        let remoteURLString: String?
    }

    struct DiscoveredServer: Identifiable, Hashable {
        let id: String
        let name: String
        let protocolLabel: String
        let connectURL: URL
    }

    @Published private(set) var mountedShares: [MountedNetworkShare] = []
    @Published private(set) var discoveredServers: [DiscoveredServer] = []
    @Published private(set) var recentServers: [String] = []
    @Published private(set) var isScanning: Bool = false
    @Published private(set) var isConnecting: Bool = false
    @Published var errorMessage: String?

    private static let recentDefaultsKey = "settings.recentNetworkServers"
    private static let maxRecentServers = 8
    private static let bonjourTypes = ["_smb._tcp", "_afpovertcp._tcp", "_webdav._tcp"]

    private let browserQueue = DispatchQueue(label: "com.rvandlik.dopus.network-browser")
    private var browsers: [String: NWBrowser] = [:]
    private var resultsByType: [String: [DiscoveredServer]] = [:]
    private var scanTimerTask: Task<Void, Never>?
    nonisolated(unsafe) private var mountObservers: [any NSObjectProtocol] = []

    deinit {
        for observer in mountObservers {
            NSWorkspace.shared.notificationCenter.removeObserver(observer)
        }
        for browser in browsers.values {
            browser.cancel()
        }
    }

    func start() {
        stop()
        loadRecentServers()
        refreshMountedShares()
        installMountObservers()
        startBonjourDiscovery()
    }

    func stop() {
        scanTimerTask?.cancel()
        scanTimerTask = nil
        for browser in browsers.values {
            browser.cancel()
        }
        browsers.removeAll()
        resultsByType.removeAll()
        isScanning = false

        for observer in mountObservers {
            NSWorkspace.shared.notificationCenter.removeObserver(observer)
        }
        mountObservers.removeAll()
    }

    func refresh() {
        errorMessage = nil
        refreshMountedShares()
        for browser in browsers.values {
            browser.cancel()
        }
        browsers.removeAll()
        resultsByType.removeAll()
        discoveredServers = []
        startBonjourDiscovery()
    }

    func refreshMountedShares() {
        let keys: [URLResourceKey] = [
            .volumeNameKey,
            .volumeIsLocalKey,
            .volumeURLForRemountingKey
        ]
        let urls = FileManager.default.mountedVolumeURLs(
            includingResourceValuesForKeys: keys,
            options: .skipHiddenVolumes
        ) ?? []

        var shares: [MountedNetworkShare] = []
        for url in urls {
            let values = try? url.resourceValues(forKeys: Set(keys))
            guard values?.volumeIsLocal == false else { continue }
            let name = values?.volumeName ?? url.lastPathComponent
            let remote = values?.volumeURLForRemounting?.absoluteString
            shares.append(
                MountedNetworkShare(
                    id: url.path,
                    name: name,
                    url: url,
                    remoteURLString: remote
                )
            )
        }
        mountedShares = shares.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    func connect(address: String) async -> URL? {
        guard let url = NetworkURLHelper.normalizeServerURL(address) else {
            errorMessage = String(localized: "Enter a valid server address (e.g. smb://server/share).")
            return nil
        }
        let mounted = await mount(url: url)
        if mounted != nil {
            recordRecentServer(url.absoluteString)
        }
        return mounted
    }

    func connect(to server: DiscoveredServer) async -> URL? {
        let mounted = await mount(url: server.connectURL)
        if mounted != nil {
            recordRecentServer(server.connectURL.absoluteString)
        }
        return mounted
    }

    func mount(url: URL) async -> URL? {
        isConnecting = true
        errorMessage = nil
        defer { isConnecting = false }

        final class ResumeGate: @unchecked Sendable {
            private let lock = NSLock()
            private var resumed = false
            func tryAcquire() -> Bool {
                lock.lock()
                defer { lock.unlock() }
                if resumed { return false }
                resumed = true
                return true
            }
        }

        let result: (status: Int32, mountpoints: [String]) = await withCheckedContinuation { continuation in
            let gate = ResumeGate()
            var requestID: AsyncRequestID?
            let syncStatus = NetFSMountURLAsync(
                url as CFURL,
                nil,
                nil,
                nil,
                nil,
                nil,
                &requestID,
                DispatchQueue.main
            ) { status, _, mountpointsRef in
                guard gate.tryAcquire() else { return }
                let paths = (mountpointsRef as? [String]) ?? []
                continuation.resume(returning: (Int32(status), paths))
            }

            if syncStatus != 0, gate.tryAcquire() {
                continuation.resume(returning: (Int32(syncStatus), []))
            }
        }

        if result.status == 0 {
            refreshMountedShares()
            if let first = result.mountpoints.first, !first.isEmpty {
                return URL(fileURLWithPath: first)
            }
            return nil
        }

        // User cancelled authentication dialog (ECANCELED or Carbon userCanceledErr -128).
        if result.status == ECANCELED || result.status == -128 {
            return nil
        }

        let posixMessage = String(cString: strerror(result.status))
        if !posixMessage.isEmpty && result.status > 0 {
            errorMessage = posixMessage
        } else {
            errorMessage = "Could not connect to server (error \(result.status))."
        }
        return nil
    }

    func eject(_ share: MountedNetworkShare) {
        errorMessage = nil
        let targetURL = share.url
        Task {
            do {
                try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
                    DispatchQueue.global(qos: .userInitiated).async {
                        do {
                            try NSWorkspace.shared.unmountAndEjectDevice(at: targetURL)
                            continuation.resume()
                        } catch {
                            continuation.resume(throwing: error)
                        }
                    }
                }
                refreshMountedShares()
            } catch {
                errorMessage = error.localizedDescription
            }
        }
    }

    func removeRecent(_ address: String) {
        recentServers.removeAll { $0.caseInsensitiveCompare(address) == .orderedSame }
        saveRecentServers()
    }

    // MARK: - Private helpers

    private func installMountObservers() {
        let nc = NSWorkspace.shared.notificationCenter
        let mountObs = nc.addObserver(
            forName: NSWorkspace.didMountNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.refreshMountedShares()
            }
        }
        let unmountObs = nc.addObserver(
            forName: NSWorkspace.didUnmountNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.refreshMountedShares()
            }
        }
        mountObservers = [mountObs, unmountObs]
    }

    private func startBonjourDiscovery() {
        scanTimerTask?.cancel()
        isScanning = true
        for serviceType in Self.bonjourTypes {
            let descriptor = NWBrowser.Descriptor.bonjour(type: serviceType, domain: "local.")
            let parameters = NWParameters()
            parameters.includePeerToPeer = false
            let browser = NWBrowser(for: descriptor, using: parameters)

            browser.browseResultsChangedHandler = { [weak self] results, _ in
                let rawItems: [(name: String, type: String, domain: String)] = results.compactMap { result in
                    if case let .service(name, type, domain, _) = result.endpoint {
                        return (name, type, domain)
                    }
                    return nil
                }
                Task { @MainActor [weak self] in
                    self?.applyDiscoveredItems(rawItems, for: serviceType)
                }
            }

            browser.stateUpdateHandler = { [weak self] state in
                if case .failed = state {
                    Task { @MainActor [weak self] in
                        self?.browsers.removeValue(forKey: serviceType)
                        if self?.browsers.isEmpty == true {
                            self?.isScanning = false
                        }
                    }
                }
            }

            browsers[serviceType] = browser
            browser.start(queue: browserQueue)
        }

        // Stop the initial scanning spinner after 4s while keeping live discovery active.
        scanTimerTask = Task { @MainActor [weak self] in
            do {
                try await Task.sleep(for: .seconds(4))
            } catch {
                return
            }
            guard !Task.isCancelled else { return }
            self?.isScanning = false
        }
    }

    private func applyDiscoveredItems(_ items: [(name: String, type: String, domain: String)], for serviceType: String) {
        let servers = items.compactMap { item -> DiscoveredServer? in
            guard let url = NetworkURLHelper.bonjourConnectURL(
                name: item.name,
                serviceType: item.type,
                domain: item.domain
            ) else { return nil }
            let proto = NetworkURLHelper.protocolLabel(for: item.type)
            return DiscoveredServer(
                id: "\(item.type)|\(item.domain)|\(item.name)",
                name: item.name,
                protocolLabel: proto,
                connectURL: url
            )
        }
        resultsByType[serviceType] = servers
        discoveredServers = resultsByType.values
            .flatMap { $0 }
            .sorted {
                let nameCmp = $0.name.localizedCaseInsensitiveCompare($1.name)
                if nameCmp != .orderedSame { return nameCmp == .orderedAscending }
                return $0.protocolLabel < $1.protocolLabel
            }
    }

    private func loadRecentServers() {
        recentServers = UserDefaults.standard.stringArray(forKey: Self.recentDefaultsKey) ?? []
    }

    private func saveRecentServers() {
        UserDefaults.standard.set(recentServers, forKey: Self.recentDefaultsKey)
    }

    private func recordRecentServer(_ address: String) {
        var updated = recentServers.filter { $0.caseInsensitiveCompare(address) != .orderedSame }
        updated.insert(address, at: 0)
        if updated.count > Self.maxRecentServers {
            updated = Array(updated.prefix(Self.maxRecentServers))
        }
        recentServers = updated
        saveRecentServers()
    }
}
