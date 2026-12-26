#if os(macOS)
import AppKit
#endif
#if canImport(UIKit)
import UIKit
#endif
import Foundation
import SwiftUI

@MainActor
package final class PaneViewModel: ObservableObject, Identifiable {
    package let id = UUID()

    @Published package var pathText: String {
        didSet {
            if pathText != oldValue {
                recomputeDisplayedEntries()
            }
        }
    }
    @Published package var pathSuggestions: [String] = []
    @Published package var entries: [FileEntry] = [] {
        didSet {
            recomputeDisplayedEntries()
        }
    }
    @Published package private(set) var displayedEntries: [FileEntry] = []
    @Published package private(set) var displayedItemCount: Int = 0
    @Published package private(set) var folderCount: Int = 0
    @Published package private(set) var fileCount: Int = 0
    @Published package private(set) var totalFileByteCount: Int64 = 0
    @Published package var selectedIDs: Set<String> = []
    @Published package var isLoading = false
    @Published package var errorMessage: String?

    // Sort & filter (persisted per pane, survive navigation)
    @Published package var quickFilter: String = "" {
        didSet {
            guard quickFilter != oldValue else { return }
            recomputeDisplayedEntries()
            let visibleIDs = Set(displayedEntries.map(\.id))
            let pruned = selectedIDs.intersection(visibleIDs)
            if pruned != selectedIDs {
                selectedIDs = pruned
            }
        }
    }
    @Published package var sortDescriptors: [KeyPathComparator<FileEntry>] = [KeyPathComparator(\.name, order: .forward)] {
        didSet {
            recomputeDisplayedEntries()
        }
    }

    @Published private var foldersFirst: Bool {
        didSet {
            if foldersFirst != oldValue {
                recomputeDisplayedEntries()
            }
        }
    }
    @Published private var showGitStatus: Bool
    @Published package var showHiddenFiles: Bool
    nonisolated(unsafe) private var defaultsObserver: (any NSObjectProtocol)?

    // Archive, virtual listings, and search support
    package enum VirtualListingMode: Equatable, Sendable {
        case none
        case searchResults(query: String, baseDirectory: URL)
        case branchView(baseDirectory: URL, truncated: Bool)
    }

    @Published package var isInsideArchive: Bool = false {
        didSet {
            if isInsideArchive != oldValue {
                recomputeDisplayedEntries()
            }
        }
    }
    @Published package var archiveURL: URL?
    @Published package private(set) var virtualMode: VirtualListingMode = .none {
        didSet {
            if virtualMode != oldValue {
                recomputeDisplayedEntries()
            }
        }
    }

    package var isVirtualListing: Bool {
        virtualMode != .none
    }

    package var virtualBaseDirectory: URL? {
        switch virtualMode {
        case .none:
            return nil
        case .searchResults(_, let base), .branchView(let base, _):
            return base
        }
    }

    /// Relative parent subdirectory under the active virtual listing's base folder (or `nil` if direct child / normal mode).
    package func relativeSubpath(for entry: FileEntry) -> String? {
        guard !entry.isParentNavigation, let base = virtualBaseDirectory else { return nil }
        let baseComponents = base.standardizedFileURL.pathComponents
        let parentComponents = entry.url.deletingLastPathComponent().standardizedFileURL.pathComponents
        guard parentComponents.count > baseComponents.count,
              Array(parentComponents.prefix(baseComponents.count)) == baseComponents else {
            return nil
        }
        let rel = parentComponents.dropFirst(baseComponents.count).joined(separator: "/")
        return rel.isEmpty ? nil : rel
    }

    private let archiveActor = ArchiveActor()
    private let gitStatusActor = GitStatusActor()
    private var archiveEntriesByID: [String: ArchiveEntry] = [:]
    private var archiveStack: [(archiveURL: URL, tempURL: URL?)] = []

    /// True when browsing a `.zip` archive (mutations staged atomically via `ArchiveActor`).
    package var isInsideWritableZip: Bool {
        isInsideArchive && archiveURL?.pathExtension.lowercased() == "zip" && archiveStack.isEmpty
    }

    // Inline rename
    @Published package var renamingID: String? = nil
    @Published package var renameText: String = ""

    private var previousSelectionSnapshot: Set<String> = []
    package let paneLabel: String

    private let fileSystem: FileSystemActor
    private let fileManager = FileManager.default
    private var history: [URL]
    private var historyIndex: Int

    private let watcher = WatcherActor()
    private var reloadDebounceTask: Task<Void, Never>?
    private var suggestionsTask: Task<Void, Never>?
    private var loadGeneration: UInt64 = 0
    private var lastLoadedDirectoryPath: String?

    package init(
        initialPath: String,
        fileSystem: FileSystemActor,
        paneLabel: String = "",
        restoreSavedPath: Bool = true
    ) {
        self.paneLabel = paneLabel
        self.foldersFirst = UserDefaults.standard.object(forKey: "settings.foldersFirst") as? Bool ?? true
        self.showGitStatus = UserDefaults.standard.object(forKey: "settings.showGitStatus") as? Bool ?? true
        self.showHiddenFiles = UserDefaults.standard.bool(forKey: "settings.showHiddenFiles")

        // Restore last visited path; in sandbox mode use explicit fixture paths and ignore saved UserDefaults.
        let sandboxPath = DOpusSandbox.initialPath(forPaneLabel: paneLabel)
        let savedPath = (restoreSavedPath && !paneLabel.isEmpty && !DOpusSandbox.isEnabled)
            ? UserDefaults.standard.string(forKey: "pane.\(paneLabel).path")
            : nil
        let startPath: String
        if let sb = sandboxPath, FileManager.default.fileExists(atPath: sb) {
            startPath = sb
        } else if let saved = savedPath, FileManager.default.fileExists(atPath: saved) {
            startPath = saved
        } else {
            startPath = initialPath
        }

        self.pathText = startPath
        self.fileSystem = fileSystem
        let startURL = URL(fileURLWithPath: startPath).standardizedFileURL
        self.history = [startURL]
        self.historyIndex = 0

        // Restore sort
        if !paneLabel.isEmpty {
            self.sortDescriptors = [Self.restoredDescriptor(paneLabel: paneLabel)]
        }

        defaultsObserver = NotificationCenter.default.addObserver(
            forName: UserDefaults.didChangeNotification,
            object: UserDefaults.standard,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.syncDefaultsPreferences()
            }
        }
        recomputeDisplayedEntries()
    }

    deinit {
        if let obs = defaultsObserver {
            NotificationCenter.default.removeObserver(obs)
        }
    }

    private func syncDefaultsPreferences() {
        let newFoldersFirst = UserDefaults.standard.object(forKey: "settings.foldersFirst") as? Bool ?? true
        if newFoldersFirst != foldersFirst {
            foldersFirst = newFoldersFirst
        }
        let newShowHidden = UserDefaults.standard.bool(forKey: "settings.showHiddenFiles")
        if newShowHidden != showHiddenFiles {
            showHiddenFiles = newShowHidden
            if !isInsideArchive {
                Task { await self.load() }
            }
        }
        let newShowGitStatus = UserDefaults.standard.object(forKey: "settings.showGitStatus") as? Bool ?? true
        if newShowGitStatus != showGitStatus {
            showGitStatus = newShowGitStatus
            if newShowGitStatus {
                let url = currentURL
                let gen = loadGeneration
                Task { await applyGitStatus(for: url, generation: gen) }
            } else {
                entries = entries.map { entry in
                    guard entry.gitStatus != nil else { return entry }
                    var updated = entry
                    updated.gitStatus = nil
                    return updated
                }
            }
        }
    }

    package func cleanup() {
        reloadDebounceTask?.cancel()
        reloadDebounceTask = nil
        suggestionsTask?.cancel()
        suggestionsTask = nil
        for frame in archiveStack {
            if let tempURL = frame.tempURL {
                try? fileManager.removeItem(at: tempURL.deletingLastPathComponent())
            }
        }
        archiveStack.removeAll()
        Task { await watcher.stop() }
    }

    // MARK: - Sort persistence

    package func saveSortState() {
        guard !DOpusSandbox.isEnabled else { return }
        guard !paneLabel.isEmpty, let first = sortDescriptors.first else { return }
        let keyStr: String
        switch first.keyPath {
        case \FileEntry.kindText:                   keyStr = "kind"
        case \FileEntry.size, \FileEntry.effectiveSize: keyStr = "size"
        case \FileEntry.sortableModificationDate:   keyStr = "modified"
        case \FileEntry.sortableCreationDate:       keyStr = "created"
        case \FileEntry.extensionText:              keyStr = "extension"
        case \FileEntry.permissionsText:            keyStr = "permissions"
        case \FileEntry.tagsText:                   keyStr = "tags"
        default:                                    keyStr = "name"
        }
        UserDefaults.standard.set(keyStr, forKey: "pane.\(paneLabel).sortKey")
        UserDefaults.standard.set(first.order == .reverse ? "reverse" : "forward",
                                  forKey: "pane.\(paneLabel).sortOrder")
    }

    private static func restoredDescriptor(paneLabel: String) -> KeyPathComparator<FileEntry> {
        let key   = UserDefaults.standard.string(forKey: "pane.\(paneLabel).sortKey") ?? "name"
        let order: SortOrder = UserDefaults.standard.string(forKey: "pane.\(paneLabel).sortOrder") == "reverse"
            ? .reverse : .forward
        switch key {
        case "kind":        return KeyPathComparator(\.kindText, order: order)
        case "size":        return KeyPathComparator(\.effectiveSize, order: order)
        case "modified":    return KeyPathComparator(\.sortableModificationDate, order: order)
        case "created":     return KeyPathComparator(\.sortableCreationDate, order: order)
        case "extension":   return KeyPathComparator(\.extensionText, order: order)
        case "permissions": return KeyPathComparator(\.permissionsText, order: order)
        case "tags":        return KeyPathComparator(\.tagsText, order: order)
        default:            return KeyPathComparator(\.name, order: order)
        }
    }

    package var currentURL: URL {
        if isInsideArchive, let archiveURL {
            return archiveURL.deletingLastPathComponent().standardizedFileURL
        }
        if let base = virtualBaseDirectory {
            return base.standardizedFileURL
        }
        return URL(fileURLWithPath: pathText).standardizedFileURL
    }

    package var canGoBack: Bool {
        historyIndex > 0
    }

    package var canGoForward: Bool {
        historyIndex < history.count - 1
    }

    package var canGoUp: Bool {
        if isInsideArchive || isVirtualListing { return true }
        return currentURL.deletingLastPathComponent().path != currentURL.path
    }

    package var parentNavigationEntry: FileEntry? {
        if isInsideArchive {
            let target = archiveURL?.deletingLastPathComponent() ?? fileManager.homeDirectoryForCurrentUser
            return FileEntry.parentEntry(for: target)
        }
        if let base = virtualBaseDirectory {
            return FileEntry.parentEntry(for: base)
        }
        guard canGoUp else { return nil }
        return FileEntry.parentEntry(for: currentURL.deletingLastPathComponent())
    }

    package var selectedRealCount: Int {
        selectedIDs.subtracting([FileEntry.parentNavigationID]).count
    }

    package var selectedByteCount: Int64 {
        entries
            .filter { selectedIDs.contains($0.id) && !$0.isDirectory }
            .reduce(0) { $0 + $1.size }
    }

    @discardableResult
    package func load() async -> Bool {
        cancelInlineRename()

        if isInsideArchive {
            if let archiveURL {
                await loadArchive(archiveURL)
                return errorMessage == nil
            }
            return false
        }

        switch virtualMode {
        case .branchView(let base, _):
            await enterBranchView(baseDirectory: base)
            return errorMessage == nil
        case .searchResults:
            let fm = fileManager
            let surviving = entries.filter { fm.fileExists(atPath: $0.url.path) }
            if surviving.count != entries.count {
                entries = surviving
                let validIDs = Set(displayedEntries.map(\.id))
                selectedIDs = selectedIDs.intersection(validIDs)
            }
            return true
        case .none:
            break
        }

        loadGeneration &+= 1
        let generation = loadGeneration
        let url = currentURL

        isLoading = true
        errorMessage = nil

        await DebugEventLogger.shared.log(
            category: "pane",
            action: "load-start",
            payload: ["path": url.path]
        )

        do {
            let loaded = try await fileSystem.listDirectory(url, includeHidden: showHiddenFiles)
            guard generation == loadGeneration, !isInsideArchive else { return false }

            entries = loaded
            if lastLoadedDirectoryPath == url.path {
                var validIDs = Set(loaded.map(\.id))
                if let parentID = parentNavigationEntry?.id {
                    validIDs.insert(parentID)
                }
                selectedIDs = selectedIDs.intersection(validIDs)
            } else {
                selectedIDs = []
            }
            lastLoadedDirectoryPath = url.path
            isLoading = false

            await DebugEventLogger.shared.log(
                category: "pane",
                action: "load-success",
                payload: [
                    "path": url.path,
                    "items": String(loaded.count)
                ]
            )
            // Start watching the directory for live updates before slow git status.
            await watcher.watch(url) { [weak self] in
                Task { @MainActor [weak self] in self?.scheduleReload() }
            }
            await applyGitStatus(for: url, generation: generation)
            return generation == loadGeneration
        } catch {
            guard generation == loadGeneration else { return false }
            isLoading = false
            errorMessage = error.localizedDescription
            entries = []
            selectedIDs = []
            lastLoadedDirectoryPath = nil
            await watcher.stop()
            await DebugEventLogger.shared.log(
                category: "pane",
                action: "load-failure",
                payload: [
                    "path": url.path,
                    "error": error.localizedDescription
                ]
            )
            return false
        }
    }

    /// Enrich currently loaded entries with Git working-tree status.
    /// No-op when disabled, inside an archive, outside a repo, or git is unavailable.
    private func applyGitStatus(for url: URL, generation: UInt64) async {
        guard showGitStatus, !isInsideArchive, generation == loadGeneration else { return }
        let statuses = await gitStatusActor.getStatuses(in: url)
        guard !statuses.isEmpty, generation == loadGeneration, !isInsideArchive, currentURL == url else { return }
        entries = entries.map { entry in
            let stdURL = entry.url.standardizedFileURL
            let resolvedURL = entry.url.resolvingSymlinksInPath().standardizedFileURL
            guard let status = statuses[stdURL] ?? statuses[resolvedURL] else { return entry }
            var updated = entry
            updated.gitStatus = status
            return updated
        }
    }

    /// Load archive contents when user double-clicks a supported archive file.
    package func loadArchive(_ archiveURL: URL) async {
        cancelInlineRename()
        reloadDebounceTask?.cancel()
        reloadDebounceTask = nil
        await watcher.stop()

        loadGeneration &+= 1
        let generation = loadGeneration
        isLoading = true
        errorMessage = nil
        defer {
            if generation == loadGeneration {
                isLoading = false
            }
        }

        do {
            let archiveEntries = try await archiveActor.list(archiveURL)
            guard generation == loadGeneration else { return }

            var map: [String: ArchiveEntry] = [:]
            var seenIDs = Set<String>()
            var mapped: [FileEntry] = []
            mapped.reserveCapacity(archiveEntries.count)
            for entry in archiveEntries {
                let normalizedRel = entry.id.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
                let entryURL = archiveURL.appendingPathComponent(normalizedRel.isEmpty ? entry.name : normalizedRel)
                let fileEntry = FileEntry(
                    url: entryURL,
                    isDirectory: entry.isDirectory,
                    size: entry.size,
                    modificationDate: entry.modificationDate
                )
                guard seenIDs.insert(fileEntry.id).inserted else { continue }
                map[fileEntry.id] = entry
                mapped.append(fileEntry)
            }

            archiveEntriesByID = map
            isInsideArchive = true
            virtualMode = .none
            self.archiveURL = archiveURL
            entries = mapped
            lastLoadedDirectoryPath = nil
            selectedIDs = []
            pathText = archiveURL.path + " [Archive]"
        } catch {
            guard generation == loadGeneration else { return }
            errorMessage = "Cannot open archive: \(error.localizedDescription)"
            if isInsideArchive {
                entries = []
                archiveEntriesByID = [:]
                selectedIDs = []
            }
        }
    }

    /// Feed search matches into this pane as a live virtual file listing (copy/move/rename/delete/Quick Look).
    package func feedSearchResults(_ matches: [FileEntry], query: String, baseDirectory: URL? = nil) {
        cancelInlineRename()
        reloadDebounceTask?.cancel()
        reloadDebounceTask = nil
        loadGeneration &+= 1
        Task { await watcher.stop() }

        let base = (baseDirectory ?? currentURL).standardizedFileURL
        isInsideArchive = false
        archiveURL = nil
        archiveEntriesByID = [:]

        var seen = Set<String>()
        var unique: [FileEntry] = []
        unique.reserveCapacity(matches.count)
        for entry in matches where !entry.isParentNavigation {
            if seen.insert(entry.id).inserted {
                unique.append(entry)
            }
        }

        virtualMode = .searchResults(query: query, baseDirectory: base)
        entries = unique
        selectedIDs = []
        lastLoadedDirectoryPath = nil
        errorMessage = nil
        pathText = base.path
    }

    /// Flatten all files inside nested subdirectories into this pane (Total Commander Branch View, `⌘⇧B`).
    package func enterBranchView(baseDirectory: URL? = nil) async {
        cancelInlineRename()
        reloadDebounceTask?.cancel()
        reloadDebounceTask = nil
        await watcher.stop()

        let base = (baseDirectory ?? currentURL).standardizedFileURL
        isInsideArchive = false
        archiveURL = nil
        archiveEntriesByID = [:]

        loadGeneration &+= 1
        let generation = loadGeneration
        isLoading = true
        errorMessage = nil

        do {
            let result = try await fileSystem.listFilesRecursively(
                in: base,
                includeHidden: showHiddenFiles,
                maxItems: 5000
            )
            guard generation == loadGeneration else { return }
            virtualMode = .branchView(baseDirectory: base, truncated: result.truncated)
            entries = result.entries
            selectedIDs = []
            lastLoadedDirectoryPath = nil
            pathText = base.path
            isLoading = false
        } catch is CancellationError {
            if generation == loadGeneration { isLoading = false }
        } catch {
            guard generation == loadGeneration else { return }
            isLoading = false
            errorMessage = "Branch View failed: \(error.localizedDescription)"
        }
    }

    package func toggleBranchView() async {
        if case .branchView = virtualMode {
            await exitVirtualListing()
        } else {
            await enterBranchView()
        }
    }

    /// Exit Search Results or Branch View back to its base directory listing.
    package func exitVirtualListing() async {
        guard let base = virtualBaseDirectory else { return }
        virtualMode = .none
        await navigate(to: base, addToHistory: false)
    }

    /// Open a nested archive inside the currently browsed archive via a disposable temp directory.
    package func openNestedArchive(_ entry: FileEntry) async {
        guard isInsideArchive, let parentArchive = archiveURL,
              let archiveEntry = archiveEntriesByID[entry.id] else { return }
        isLoading = true
        errorMessage = nil
        do {
            let tempURL = try await archiveActor.extractEntryToTemp(archiveEntry, from: parentArchive)
            archiveStack.append((archiveURL: parentArchive, tempURL: tempURL))
            await loadArchive(tempURL)
        } catch {
            isLoading = false
            errorMessage = "Cannot open nested archive: \(error.localizedDescription)"
        }
    }

    package func addToOpenArchive(_ urls: [URL]) async throws {
        guard isInsideWritableZip, let zipURL = archiveURL else {
            throw ArchiveError.unsupportedFormat("non-zip")
        }
        try await archiveActor.addEntries(urls, to: zipURL, inside: "")
        await loadArchive(zipURL)
    }

    package func removeFromOpenArchive(_ targets: [FileEntry]) async {
        guard isInsideWritableZip, let zipURL = archiveURL else {
            errorMessage = "Archive is read-only. Extract files first."
            return
        }
        let paths = targets.filter { !$0.isParentNavigation }.compactMap { archiveEntriesByID[$0.id]?.id }
        guard !paths.isEmpty else { return }
        do {
            try await archiveActor.removeEntries(paths, from: zipURL)
            await loadArchive(zipURL)
        } catch {
            errorMessage = "Remove from archive failed: \(error.localizedDescription)"
        }
    }

    package func renameInOpenArchive(_ entry: FileEntry, to newName: String) async {
        guard isInsideWritableZip, let zipURL = archiveURL,
              let oldPath = archiveEntriesByID[entry.id]?.id else {
            errorMessage = "Archive is read-only. Extract files first."
            return
        }
        do {
            try await archiveActor.renameEntry(oldPath, to: newName, in: zipURL)
            await loadArchive(zipURL)
        } catch {
            errorMessage = "Archive rename failed: \(error.localizedDescription)"
        }
    }

    package func createFolderInOpenArchive(name: String) async {
        guard isInsideWritableZip, let zipURL = archiveURL else {
            errorMessage = "Archive is read-only. Extract files first."
            return
        }
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, trimmed != ".", trimmed != "..", !trimmed.contains("/") else {
            errorMessage = "Invalid folder name."
            return
        }
        do {
            try await archiveActor.createFolder(trimmed, in: zipURL)
            await loadArchive(zipURL)
        } catch {
            errorMessage = "Create folder in archive failed: \(error.localizedDescription)"
        }
    }

    /// Exit archive view and return to parent archive (if nested) or parent directory.
    package func exitArchive() async {
        if let frame = archiveStack.popLast() {
            if let tempURL = frame.tempURL {
                try? fileManager.removeItem(at: tempURL.deletingLastPathComponent())
            }
            await loadArchive(frame.archiveURL)
            return
        }
        let exitedArchivePath = archiveURL?.standardizedFileURL.path
        let target = archiveURL?.deletingLastPathComponent() ?? fileManager.homeDirectoryForCurrentUser
        isInsideArchive = false
        archiveURL = nil
        archiveEntriesByID = [:]
        await navigate(to: target, selecting: exitedArchivePath)
    }

    /// Check if file is a browsable archive.
    package func isArchive(_ entry: FileEntry) -> Bool {
        guard !entry.isDirectory, !entry.isParentNavigation else { return false }
        let lowerName = entry.url.lastPathComponent.lowercased()
        if lowerName.hasSuffix(".tar.gz") || lowerName.hasSuffix(".tar.bz2") || lowerName.hasSuffix(".tar.xz") {
            return true
        }
        let ext = entry.url.pathExtension.lowercased()
        return ["zip", "tar", "tgz", "tbz2", "tbz", "txz", "7z"].contains(ext)
    }

    /// Handle double-click or search-result navigation: directories, archives, or files.
    package func navigateTo(_ url: URL) async {
        var isDir: ObjCBool = false
        guard fileManager.fileExists(atPath: url.path, isDirectory: &isDir) else { return }

        if isDir.boolValue {
            await navigate(to: url)
        } else if isArchive(FileEntry(url: url, isDirectory: false, size: 0, modificationDate: nil)) {
            await loadArchive(url)
        } else {
            await navigate(to: url.deletingLastPathComponent(), selecting: url.path)
        }
    }

    /// Debounced reload: coalesces rapid filesystem events into a single `load()` call.
    private func scheduleReload() {
        reloadDebounceTask?.cancel()
        reloadDebounceTask = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(350))
            guard !Task.isCancelled else { return }
            guard let self, self.renamingID == nil else { return }
            await self.load()
        }
    }

    package func navigateToCurrentPathField() async {
        let trimmed = pathText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        let expanded = (trimmed as NSString).expandingTildeInPath
        await navigate(to: URL(fileURLWithPath: expanded))
    }

    package func computePathSuggestions(for overrideText: String? = nil) {
        let text = overrideText ?? pathText
        suggestionsTask?.cancel()
        suggestionsTask = Task { [weak self] in
            guard let self else { return }
            let results = await self.fileSystem.pathCompletions(for: text)
            guard !Task.isCancelled else { return }
            if overrideText == nil && self.pathText != text { return }
            self.pathSuggestions = results
        }
    }

    package func clearPathSuggestions() {
        suggestionsTask?.cancel()
        suggestionsTask = nil
        pathSuggestions = []
    }

    // MARK: - Filtered + sorted cache of entries

    private func recomputeDisplayedEntries() {
        let q = quickFilter.trimmingCharacters(in: .whitespacesAndNewlines)
        let filtered: [FileEntry]
        if q.isEmpty {
            filtered = entries
        } else {
            filtered = entries.filter {
                $0.name.localizedCaseInsensitiveContains(q) ||
                $0.kindText.localizedCaseInsensitiveContains(q)
            }
        }
        var sorted = sortDescriptors.isEmpty ? filtered : filtered.sorted(using: sortDescriptors)
        if foldersFirst {
            let dirs = sorted.filter(\.isDirectory)
            let files = sorted.filter { !$0.isDirectory }
            sorted = dirs + files
        }
        let itemCount = sorted.count
        if let parent = parentNavigationEntry {
            sorted.insert(parent, at: 0)
        }
        displayedEntries = sorted
        displayedItemCount = itemCount

        var folders = 0
        var files = 0
        var totalBytes: Int64 = 0
        for e in entries {
            if e.isDirectory {
                folders += 1
            } else {
                files += 1
                totalBytes += e.size
            }
        }
        folderCount = folders
        fileCount = files
        totalFileByteCount = totalBytes
    }

    package func startInlineRename(_ entry: FileEntry) {
        guard !entry.isParentNavigation, (!isInsideArchive || isInsideWritableZip) else { return }
        renamingID = entry.id
        renameText = entry.name
    }

    package func cancelInlineRename() {
        renamingID = nil
        renameText = ""
    }

    package func commitInlineRename() async {
        guard let id = renamingID,
              let entry = entries.first(where: { $0.id == id }) else {
            cancelInlineRename(); return
        }
        let name = renameText
        cancelInlineRename()
        await rename(entry, to: name)
    }

    package func navigate(to url: URL, addToHistory: Bool = true, selecting preferredID: String? = nil) async {
        cancelInlineRename()
        let previousInsideArchive = isInsideArchive
        let previousArchiveURL = archiveURL
        let previousArchiveEntries = archiveEntriesByID
        let previousVirtualMode = virtualMode
        let previousEntries = entries
        let previousSelected = selectedIDs
        let previousPath = pathText
        let previousHistory = history
        let previousHistoryIndex = historyIndex

        isInsideArchive = false
        archiveURL = nil
        archiveEntriesByID = [:]
        virtualMode = .none

        let normalized = url.standardizedFileURL
        pathText = normalized.path

        await DebugEventLogger.shared.log(
            category: "pane",
            action: "navigate",
            payload: [
                "path": normalized.path,
                "history": addToHistory ? "append" : "no"
            ]
        )

        let ok = await load()
        guard ok, errorMessage == nil else {
            // Preserve previous valid view/path if load failed or was superseded.
            if errorMessage != nil {
                isInsideArchive = previousInsideArchive
                archiveURL = previousArchiveURL
                archiveEntriesByID = previousArchiveEntries
                virtualMode = previousVirtualMode
                entries = previousEntries
                selectedIDs = previousSelected
                pathText = previousPath
                history = previousHistory
                historyIndex = previousHistoryIndex
            }
            return
        }

        RecentFoldersStore.shared.record(path: normalized.path)

        if !paneLabel.isEmpty && !DOpusSandbox.isEnabled {
            UserDefaults.standard.set(normalized.path, forKey: "pane.\(paneLabel).path")
        }

        if addToHistory {
            if historyIndex < history.count - 1 {
                history = Array(history.prefix(historyIndex + 1))
            }
            if history.last != normalized {
                history.append(normalized)
                historyIndex = history.count - 1
            }
        }

        if let preferredID {
            let normalizedPreferred = URL(fileURLWithPath: preferredID).resolvingSymlinksInPath().standardizedFileURL.path
            if let match = entries.first(where: {
                $0.id == preferredID ||
                $0.url.resolvingSymlinksInPath().standardizedFileURL.path == normalizedPreferred
            }) {
                selectedIDs = [match.id]
            } else if let parentID = parentNavigationEntry?.id {
                selectedIDs = [parentID]
            }
        } else if let parentID = parentNavigationEntry?.id {
            selectedIDs = [parentID]
        }
    }

    package func goBack() async {
        guard canGoBack else { return }
        cancelInlineRename()
        let prevIndex = historyIndex
        let prevPath = pathText
        let prevVirtualMode = virtualMode
        isInsideArchive = false
        archiveURL = nil
        archiveEntriesByID = [:]
        virtualMode = .none
        historyIndex -= 1
        pathText = history[historyIndex].path
        await DebugEventLogger.shared.log(category: "pane", action: "back", payload: ["path": pathText])
        let ok = await load()
        if ok && !paneLabel.isEmpty && !DOpusSandbox.isEnabled {
            UserDefaults.standard.set(pathText, forKey: "pane.\(paneLabel).path")
        } else if !ok && errorMessage != nil {
            historyIndex = prevIndex
            pathText = prevPath
            virtualMode = prevVirtualMode
        }
    }

    package func goForward() async {
        guard canGoForward else { return }
        cancelInlineRename()
        let prevIndex = historyIndex
        let prevPath = pathText
        let prevVirtualMode = virtualMode
        isInsideArchive = false
        archiveURL = nil
        archiveEntriesByID = [:]
        virtualMode = .none
        historyIndex += 1
        pathText = history[historyIndex].path
        await DebugEventLogger.shared.log(category: "pane", action: "forward", payload: ["path": pathText])
        let ok = await load()
        if ok && !paneLabel.isEmpty && !DOpusSandbox.isEnabled {
            UserDefaults.standard.set(pathText, forKey: "pane.\(paneLabel).path")
        } else if !ok && errorMessage != nil {
            historyIndex = prevIndex
            pathText = prevPath
            virtualMode = prevVirtualMode
        }
    }

    package func goUp() async {
        if isInsideArchive {
            await exitArchive()
            return
        }
        if isVirtualListing {
            await exitVirtualListing()
            return
        }
        let exitedPath = currentURL.path
        let parent = currentURL.deletingLastPathComponent()
        guard parent.path != currentURL.path else { return }
        await DebugEventLogger.shared.log(category: "pane", action: "up", payload: ["from": exitedPath, "to": parent.path])
        await navigate(to: parent, selecting: exitedPath)
    }

    package func openEntryIfDirectory(_ entry: FileEntry) async {
        if entry.isParentNavigation {
            await goUp()
            return
        }
        guard entry.isDirectory else { return }
        await navigate(to: entry.url)
    }

    package func selectedURLs() -> [URL] {
        displayedEntries
            .filter { !$0.isParentNavigation && selectedIDs.contains($0.id) }
            .map(\.url)
    }

    package var selectedEntry: FileEntry? {
        displayedEntries.first(where: { !$0.isParentNavigation && selectedIDs.contains($0.id) })
    }

    package var selectedEntryForOpen: FileEntry? {
        if selectedIDs == [FileEntry.parentNavigationID] {
            return parentNavigationEntry
        }
        return displayedEntries.first(where: { !$0.isParentNavigation && selectedIDs.contains($0.id) })
    }

    /// Open selected item: navigate into a folder (or parent `..`), browse an archive, or launch a file with the default app.
    package func openSelected() {
        guard let entry = selectedEntryForOpen else { return }
        if entry.isParentNavigation {
            Task { await goUp() }
            return
        }
        if isInsideArchive {
            errorMessage = "Archives are read-only. Use Copy (F5) or Extract to open items."
            return
        }
        if entry.isDirectory {
            Task { await openEntryIfDirectory(entry) }
        } else if isArchive(entry) {
            Task { await loadArchive(entry.url) }
        } else {
            #if os(macOS)
            NSWorkspace.shared.open(entry.url)
            #elseif canImport(UIKit)
            Task { @MainActor in
                await UIApplication.shared.open(entry.url)
            }
            #endif
        }
    }

    // MARK: - Selection helpers

    private var visibleRealEntries: [FileEntry] {
        displayedEntries.filter { !$0.isParentNavigation }
    }

    package func selectAll() {
        selectedIDs = Set(visibleRealEntries.map(\.id))
    }

    package func invertSelection() {
        let all = Set(visibleRealEntries.map(\.id))
        selectedIDs = all.subtracting(selectedIDs)
    }

    /// Select every visible non-directory entry whose file extension matches the currently selected item.
    package func selectByExtension() {
        guard let entry = selectedEntry, !entry.isDirectory else { return }
        let ext = entry.extensionText
        selectedIDs = Set(visibleRealEntries.filter { !$0.isDirectory && $0.extensionText == ext }.map(\.id))
    }

    // MARK: - New folder

    package func createNewFolder(name: String) async {
        if isInsideWritableZip {
            await createFolderInOpenArchive(name: name)
            return
        }
        guard !isInsideArchive else {
            errorMessage = "Archive is read-only. Extract files first."
            return
        }
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, trimmed != ".", trimmed != "..", !trimmed.contains("/") else {
            errorMessage = "Invalid folder name."
            return
        }
        let folderURL = currentURL.appendingPathComponent(trimmed)
        do {
            try await fileSystem.createDirectory(at: folderURL)
            await DebugEventLogger.shared.log(
                category: "pane", action: "new-folder",
                payload: ["path": folderURL.path]
            )
            await load()
            let targetNorm = folderURL.resolvingSymlinksInPath().standardizedFileURL.path
            if let match = entries.first(where: {
                $0.id == folderURL.path ||
                $0.url.resolvingSymlinksInPath().standardizedFileURL.path == targetNorm
            }) {
                selectedIDs = [match.id]
            }
        } catch {
            errorMessage = "Create folder failed: \(error.localizedDescription)"
        }
    }

    // MARK: - Command dispatch

    /// Handle pane-level commands dispatched from the global key monitor.
    /// App-level commands (copy/move/newFolder/rename/trash) are handled in ContentView.
    /// Asynchronously calculate recursive sizes for the provided folders (or all folders in view if empty).
    package func calculateFolderSizes(for targets: [FileEntry]) async {
        guard !isInsideArchive else { return }
        let dirs: [FileEntry]
        let requested = targets.filter { $0.isDirectory && !$0.isParentNavigation }
        if requested.isEmpty {
            dirs = displayedEntries.filter { $0.isDirectory && !$0.isParentNavigation }
        } else {
            dirs = requested
        }
        guard !dirs.isEmpty else { return }

        let generation = loadGeneration
        for dir in dirs {
            guard generation == loadGeneration, !isInsideArchive else { return }
            do {
                let measured = try await FileInspectorService.folderSize(at: dir.url)
                guard generation == loadGeneration, !isInsideArchive else { return }
                if let idx = entries.firstIndex(where: { $0.id == dir.id }) {
                    entries[idx].calculatedFolderSize = measured.bytes
                }
            } catch {
                continue
            }
        }
    }

    package func toggleShowHiddenFiles() {
        UserDefaults.standard.set(!showHiddenFiles, forKey: "settings.showHiddenFiles")
    }

    package func toggleTag(_ tag: String, on targets: [FileEntry]) async {
        guard !isInsideArchive else {
            errorMessage = "Archive is read-only. Extract files first."
            return
        }
        let realTargets = targets.filter { !$0.isParentNavigation }
        guard !realTargets.isEmpty else { return }

        let allHaveTag = realTargets.allSatisfy { $0.tags.contains(tag) }
        var firstError: Error?
        for entry in realTargets {
            var updated = entry.tags
            if allHaveTag {
                updated.removeAll { $0 == tag }
            } else if !updated.contains(tag) {
                updated.append(tag)
            }
            do {
                try await fileSystem.setTags(updated, on: entry.url)
            } catch {
                if firstError == nil { firstError = error }
            }
        }
        await load()
        if let firstError {
            errorMessage = "Tag update failed: \(firstError.localizedDescription)"
        }
    }

    package func clearTags(on targets: [FileEntry]) async {
        guard !isInsideArchive else {
            errorMessage = "Archive is read-only. Extract files first."
            return
        }
        let realTargets = targets.filter { !$0.isParentNavigation }
        guard !realTargets.isEmpty else { return }

        var firstError: Error?
        for entry in realTargets {
            do {
                try await fileSystem.setTags([], on: entry.url)
            } catch {
                if firstError == nil { firstError = error }
            }
        }
        await load()
        if let firstError {
            errorMessage = "Clear tags failed: \(firstError.localizedDescription)"
        }
    }

    package func dispatch(_ command: PaneCommand) {
        switch command {
        case .selectAll:         selectAll()
        case .invertSelection:   invertSelection()
        case .selectByExtension: selectByExtension()
        case .navigateUp:        Task { await goUp() }
        case .goBack:            Task { await goBack() }
        case .goForward:         Task { await goForward() }
        case .openSelected:      openSelected()
        case .quickLook, .rename, .copyToOther, .moveToOther, .newFolder, .moveToTrash, .viewFile:
            break   // handled by platform host view
        }
    }

    /// Returns `ArchiveEntry` records corresponding to the given `FileEntry` IDs when browsing an archive.
    package func archiveEntries(for ids: Set<String>) -> [ArchiveEntry] {
        displayedEntries
            .filter { !$0.isParentNavigation && ids.contains($0.id) }
            .compactMap { archiveEntriesByID[$0.id] }
    }

    /// Returns `ArchiveEntry` records currently selected when browsing an archive.
    package func selectedArchiveEntries() -> [ArchiveEntry] {
        archiveEntries(for: selectedIDs)
    }

    /// Extract entries (or all entries if empty) from an archive into `destination`.
    package func extractArchive(
        from archiveURL: URL,
        entries: [ArchiveEntry] = [],
        to destination: URL
    ) async throws {
        try await archiveActor.extract(entries, from: archiveURL, to: destination)
    }

    package func moveToTrash(_ entry: FileEntry) async {
        await moveToTrash([entry])
    }

    package func moveToTrash(_ entries: [FileEntry]) async {
        if isInsideWritableZip {
            await removeFromOpenArchive(entries)
            return
        }
        guard !isInsideArchive else {
            errorMessage = "Archive is read-only. Extract files first."
            return
        }
        let targets = entries.filter { !$0.isParentNavigation }
        guard !targets.isEmpty else { return }
        var firstError: Error?
        for entry in targets {
            do {
                try await fileSystem.moveToTrash(entry.url)
                await DebugEventLogger.shared.log(
                    category: "pane",
                    action: "trash",
                    payload: ["path": entry.url.path]
                )
            } catch {
                if firstError == nil { firstError = error }
                await DebugEventLogger.shared.log(
                    category: "pane",
                    action: "trash-failed",
                    payload: [
                        "path": entry.url.path,
                        "error": error.localizedDescription
                    ]
                )
            }
        }
        await load()
        if let firstError {
            errorMessage = "Move to Trash failed: \(firstError.localizedDescription)"
        }
    }

    package func deletePermanently(_ entry: FileEntry) async {
        await deletePermanently([entry])
    }

    package func deletePermanently(_ entries: [FileEntry]) async {
        if isInsideWritableZip {
            await removeFromOpenArchive(entries)
            return
        }
        guard !isInsideArchive else {
            errorMessage = "Archive is read-only. Extract files first."
            return
        }
        let targets = entries.filter { !$0.isParentNavigation }
        guard !targets.isEmpty else { return }
        var firstError: Error?
        for entry in targets {
            do {
                try await fileSystem.deletePermanently(entry.url)
                await DebugEventLogger.shared.log(
                    category: "pane",
                    action: "delete-permanently",
                    payload: ["path": entry.url.path]
                )
            } catch {
                if firstError == nil { firstError = error }
                await DebugEventLogger.shared.log(
                    category: "pane",
                    action: "delete-permanently-failed",
                    payload: [
                        "path": entry.url.path,
                        "error": error.localizedDescription
                    ]
                )
            }
        }
        await load()
        if let firstError {
            errorMessage = "Delete failed: \(firstError.localizedDescription)"
        }
    }

    package func rename(_ entry: FileEntry, to newName: String) async {
        guard !entry.isParentNavigation else { return }
        if isInsideWritableZip {
            await renameInOpenArchive(entry, to: newName)
            return
        }
        guard !isInsideArchive else {
            errorMessage = "Archive is read-only. Extract files first."
            return
        }
        let trimmed = newName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, trimmed != entry.name else { return }
        guard trimmed != ".", trimmed != "..", !trimmed.contains("/"), !trimmed.contains(":") else {
            errorMessage = "Invalid file name."
            return
        }

        do {
            let destination = try await fileSystem.rename(entry.url, to: trimmed)
            await DebugEventLogger.shared.log(
                category: "pane",
                action: "rename",
                payload: [
                    "from": entry.url.path,
                    "to": destination.path
                ]
            )
            if case .searchResults = virtualMode,
               let idx = entries.firstIndex(where: { $0.id == entry.id }) {
                var updated = FileEntry(
                    url: destination,
                    isDirectory: entry.isDirectory,
                    size: entry.size,
                    modificationDate: Date(),
                    contentType: entry.contentType,
                    creationDate: entry.creationDate,
                    posixPermissions: entry.posixPermissions,
                    tags: entry.tags
                )
                updated.gitStatus = entry.gitStatus
                updated.calculatedFolderSize = entry.calculatedFolderSize
                entries[idx] = updated
                if selectedIDs.contains(entry.id) {
                    selectedIDs.remove(entry.id)
                    selectedIDs.insert(updated.id)
                }
            } else if virtualMode == .none {
                selectedIDs = [destination.path, destination.standardizedFileURL.path]
            }
            await load()
        } catch {
            errorMessage = "Rename failed: \(error.localizedDescription)"
            await DebugEventLogger.shared.log(
                category: "pane",
                action: "rename-failed",
                payload: [
                    "from": entry.url.path,
                    "error": error.localizedDescription
                ]
            )
        }
    }

    package func duplicate(_ entry: FileEntry) async {
        guard !entry.isParentNavigation else { return }
        guard !isInsideArchive else {
            errorMessage = "Archive is read-only. Extract files first."
            return
        }
        do {
            let destination = try await fileSystem.duplicate(entry.url)
            await DebugEventLogger.shared.log(
                category: "pane",
                action: "duplicate",
                payload: [
                    "from": entry.url.path,
                    "to": destination.path
                ]
            )
            await load()
        } catch {
            errorMessage = "Duplicate failed: \(error.localizedDescription)"
            await DebugEventLogger.shared.log(
                category: "pane",
                action: "duplicate-failed",
                payload: [
                    "from": entry.url.path,
                    "error": error.localizedDescription
                ]
            )
        }
    }

    package func compress(_ entry: FileEntry) async {
        guard !entry.isParentNavigation else { return }
        guard !isInsideArchive else {
            errorMessage = "Archive is read-only. Extract files first."
            return
        }
        #if os(macOS)
        let baseZipURL: URL
        if entry.isDirectory {
            baseZipURL = entry.url.deletingLastPathComponent().appendingPathComponent(entry.url.lastPathComponent + ".zip")
        } else {
            baseZipURL = entry.url.deletingPathExtension().appendingPathExtension("zip")
        }
        let zipURL = uniqueSiblingURL(for: baseZipURL, suffix: "")

        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/ditto")
        process.arguments = [
            "-c",
            "-k",
            "--sequesterRsrc",
            "--keepParent",
            entry.url.lastPathComponent,
            zipURL.lastPathComponent
        ]
        process.currentDirectoryURL = entry.url.deletingLastPathComponent()
        process.standardInput = FileHandle.nullDevice
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice

        do {
            try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
                process.terminationHandler = { p in
                    if p.terminationStatus == 0 {
                        continuation.resume()
                    } else {
                        continuation.resume(throwing: NSError(
                            domain: "DOpus",
                            code: Int(p.terminationStatus),
                            userInfo: [NSLocalizedDescriptionKey: "ditto returned \(p.terminationStatus)"]
                        ))
                    }
                }
                do {
                    try process.run()
                } catch {
                    continuation.resume(throwing: error)
                }
            }

            await DebugEventLogger.shared.log(
                category: "pane",
                action: "compress",
                payload: [
                    "from": entry.url.path,
                    "to": zipURL.path
                ]
            )
            await load()
        } catch {
            errorMessage = "Compress failed: \(error.localizedDescription)"
            await DebugEventLogger.shared.log(
                category: "pane",
                action: "compress-failed",
                payload: [
                    "from": entry.url.path,
                    "to": zipURL.path,
                    "error": error.localizedDescription
                ]
            )
        }
        #else
        errorMessage = "Compress is not supported on this platform."
        #endif
    }

    private func uniqueSiblingURL(for url: URL, suffix: String) -> URL {
        let directory = url.deletingLastPathComponent()
        let ext = url.pathExtension
        let baseName: String
        if ext.isEmpty {
            baseName = url.lastPathComponent
        } else {
            baseName = String(url.lastPathComponent.dropLast(ext.count + 1))
        }

        var attempt = 0
        var candidate: URL
        repeat {
            let numberedSuffix = attempt == 0 ? suffix : "\(suffix) \(attempt)"
            let fileName = ext.isEmpty ? baseName + numberedSuffix : baseName + numberedSuffix + "." + ext
            candidate = directory.appendingPathComponent(fileName)
            attempt += 1
        } while fileManager.fileExists(atPath: candidate.path)

        return candidate
    }

    package func logSelectionIfChanged(label: String) {
        guard selectedIDs != previousSelectionSnapshot else { return }
        previousSelectionSnapshot = selectedIDs

        let selectedNames = entries
            .filter { selectedIDs.contains($0.id) }
            .map(\.name)
            .joined(separator: ",")

        Task {
            await DebugEventLogger.shared.log(
                category: "pane-selection",
                action: "changed",
                payload: [
                    "pane": label,
                    "count": String(selectedIDs.count),
                    "names": selectedNames
                ]
            )
        }
    }
}
