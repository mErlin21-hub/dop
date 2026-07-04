#if os(macOS)
import AppKit
#endif
import Foundation
import SwiftUI

@MainActor
package final class PaneViewModel: ObservableObject {
    @Published package var pathText: String
    @Published package var pathSuggestions: [String] = []
    @Published package var entries: [FileEntry] = []
    @Published package var selectedIDs: Set<String> = []
    @Published package var isLoading = false
    @Published package var errorMessage: String?

    // Sort & filter (persisted per pane, survive navigation)
    @Published package var quickFilter: String = ""
    @Published package var sortDescriptors: [KeyPathComparator<FileEntry>] = [KeyPathComparator(\.name, order: .forward)]

    @AppStorage("settings.foldersFirst") private var foldersFirst: Bool = true
    @AppStorage("settings.showGitStatus") private var showGitStatus: Bool = true

    // Archive and search support
    @Published package var isInsideArchive: Bool = false
    @Published package var archiveURL: URL?
    private let archiveActor = ArchiveActor()
    private let gitStatusActor = GitStatusActor()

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

    package init(initialPath: String, fileSystem: FileSystemActor, paneLabel: String = "") {
        self.paneLabel = paneLabel

        // Restore last visited path; fall back to initialPath if missing/deleted
        let savedPath = paneLabel.isEmpty ? nil
            : UserDefaults.standard.string(forKey: "pane.\(paneLabel).path")
        let startPath: String
        if let saved = savedPath, FileManager.default.fileExists(atPath: saved) {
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
    }

    // MARK: - Sort persistence

    package func saveSortState() {
        guard !paneLabel.isEmpty, let first = sortDescriptors.first else { return }
        let keyStr: String
        switch first.keyPath {
        case \FileEntry.kindText:                   keyStr = "kind"
        case \FileEntry.size:                       keyStr = "size"
        case \FileEntry.sortableModificationDate:   keyStr = "modified"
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
        case "kind":     return KeyPathComparator(\.kindText, order: order)
        case "size":     return KeyPathComparator(\.size, order: order)
        case "modified": return KeyPathComparator(\.sortableModificationDate, order: order)
        default:         return KeyPathComparator(\.name, order: order)
        }
    }

    package var currentURL: URL {
        URL(fileURLWithPath: pathText).standardizedFileURL
    }

    package var canGoBack: Bool {
        historyIndex > 0
    }

    package var canGoForward: Bool {
        historyIndex < history.count - 1
    }

    package var selectedByteCount: Int64 {
        entries
            .filter { selectedIDs.contains($0.id) && !$0.isDirectory }
            .reduce(0) { $0 + $1.size }
    }

    package var folderCount: Int {
        entries.filter(\.isDirectory).count
    }

    package var fileCount: Int {
        entries.filter { !$0.isDirectory }.count
    }

    package var totalFileByteCount: Int64 {
        entries.filter { !$0.isDirectory }.reduce(0) { $0 + $1.size }
    }

    package func load() async {
        isLoading = true
        errorMessage = nil
        defer { isLoading = false }

        await DebugEventLogger.shared.log(
            category: "pane",
            action: "load-start",
            payload: ["path": currentURL.path]
        )

        do {
            let url = currentURL
            entries = try await fileSystem.listDirectory(url)
            selectedIDs = []
            await applyGitStatus(for: url)
            await DebugEventLogger.shared.log(
                category: "pane",
                action: "load-success",
                payload: [
                    "path": url.path,
                    "items": String(entries.count)
                ]
            )
            // Start watching the directory for live updates.
            await watcher.watch(url) { [weak self] in
                Task { @MainActor [weak self] in self?.scheduleReload() }
            }
        } catch {
            errorMessage = error.localizedDescription
            entries = []
            selectedIDs = []
            await watcher.stop()
            await DebugEventLogger.shared.log(
                category: "pane",
                action: "load-failure",
                payload: [
                    "path": currentURL.path,
                    "error": error.localizedDescription
                ]
            )
        }
    }

    /// Enrich currently loaded entries with Git working-tree status.
    /// No-op when disabled, inside an archive, outside a repo, or git is unavailable.
    private func applyGitStatus(for url: URL) async {
        guard showGitStatus, !isInsideArchive else { return }
        let statuses = await gitStatusActor.getStatuses(in: url)
        guard !statuses.isEmpty, currentURL == url else { return }
        entries = entries.map { entry in
            guard let status = statuses[entry.url.standardizedFileURL] else { return entry }
            var updated = entry
            updated.gitStatus = status
            return updated
        }
    }

    /// Load archive contents when user double-clicks a .zip file.
    package func loadArchive(_ archiveURL: URL) async {
        isLoading = true
        errorMessage = nil
        defer { isLoading = false }

        do {
            let archiveEntries = try await archiveActor.list(archiveURL)
            
            // Convert ArchiveEntry to FileEntry for UI
            entries = archiveEntries.map { entry in
                FileEntry(
                    url: archiveURL.appendingPathComponent(entry.name),
                    isDirectory: entry.isDirectory,
                    size: entry.size,
                    modificationDate: entry.modificationDate
                )
            }
            
            isInsideArchive = true
            self.archiveURL = archiveURL
            selectedIDs = []
            pathText = archiveURL.path + " [Archive]"
        } catch {
            errorMessage = "Cannot open archive: \(error.localizedDescription)"
            entries = []
            selectedIDs = []
        }
    }

    /// Exit archive view and return to normal directory navigation.
    package func exitArchive() async {
        isInsideArchive = false
        archiveURL = nil
#if os(iOS) || os(tvOS) || os(watchOS)
        pathText = NSHomeDirectory()
#else
        pathText = fileManager.homeDirectoryForCurrentUser.path
#endif
        await load()
    }

    /// Check if file is an archive.
    package func isArchive(_ entry: FileEntry) -> Bool {
        let ext = entry.url.pathExtension.lowercased()
        return ext == "zip" || ext == "tar" || ext == "gz" || ext == "7z"
    }

    /// Handle double-click navigation: archive files or directories.
    package func navigateTo(_ url: URL) async {
        if isArchive(FileEntry(url: url, isDirectory: false, size: 0, modificationDate: nil)) {
            await loadArchive(url)
        } else {
            var isDir: ObjCBool = false
            if fileManager.fileExists(atPath: url.path, isDirectory: &isDir), isDir.boolValue {
                pathText = url.path
                await load()
            }
        }
    }

    /// Debounced reload: coalesces rapid filesystem events into a single `load()` call.
    private func scheduleReload() {
        reloadDebounceTask?.cancel()
        reloadDebounceTask = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(350))
            guard !Task.isCancelled else { return }
            await self?.load()
        }
    }

    package func navigateToCurrentPathField() async {
        await navigate(to: currentURL)
    }

    package func computePathSuggestions() {
        let text = pathText
        Task {
            let results = await fileSystem.pathCompletions(for: text)
            pathSuggestions = results
        }
    }

    package func clearPathSuggestions() {
        pathSuggestions = []
    }

    // MARK: - Filtered + sorted view of entries

    package var displayedEntries: [FileEntry] {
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
            let dirs  = sorted.filter(\.isDirectory)
            let files = sorted.filter { !$0.isDirectory }
            sorted = dirs + files
        }
        return sorted
    }

    package func startInlineRename(_ entry: FileEntry) {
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

    package func navigate(to url: URL, addToHistory: Bool = true) async {
        let normalized = url.standardizedFileURL
        pathText = normalized.path
        if !paneLabel.isEmpty {
            UserDefaults.standard.set(normalized.path, forKey: "pane.\(paneLabel).path")
        }

        await DebugEventLogger.shared.log(
            category: "pane",
            action: "navigate",
            payload: [
                "path": normalized.path,
                "history": addToHistory ? "append" : "no"
            ]
        )

        if addToHistory {
            if historyIndex < history.count - 1 {
                history = Array(history.prefix(historyIndex + 1))
            }
            if history.last != normalized {
                history.append(normalized)
                historyIndex = history.count - 1
            }
        }

        await load()
    }

    package func goBack() async {
        guard canGoBack else { return }
        historyIndex -= 1
        pathText = history[historyIndex].path
        await DebugEventLogger.shared.log(category: "pane", action: "back", payload: ["path": pathText])
        await load()
    }

    package func goForward() async {
        guard canGoForward else { return }
        historyIndex += 1
        pathText = history[historyIndex].path
        await DebugEventLogger.shared.log(category: "pane", action: "forward", payload: ["path": pathText])
        await load()
    }

    package func goUp() async {
        let parent = currentURL.deletingLastPathComponent()
        guard parent.path != currentURL.path else { return }
        await DebugEventLogger.shared.log(category: "pane", action: "up", payload: ["from": currentURL.path, "to": parent.path])
        await navigate(to: parent)
    }

    package func openEntryIfDirectory(_ entry: FileEntry) async {
        guard entry.isDirectory else { return }
        await navigate(to: entry.url)
    }

    package func selectedURLs() -> [URL] {
        entries
            .filter { selectedIDs.contains($0.id) }
            .map(\.url)
    }

    package var selectedEntry: FileEntry? {
        guard let id = selectedIDs.first else { return nil }
        return entries.first(where: { $0.id == id })
    }

    package func openSelectedIfDirectory() {
        guard let entry = selectedEntry, entry.isDirectory else { return }
        Task { await openEntryIfDirectory(entry) }
    }

    /// Open selected item: navigate into a folder, or launch a file with the default app.
    package func openSelected() {
        guard let entry = selectedEntry else { return }
        if entry.isDirectory {
            Task { await openEntryIfDirectory(entry) }
        } else {
            #if os(macOS)
            NSWorkspace.shared.open(entry.url)
            #else
            Task { @MainActor in
                await UIKit.UIApplication.shared.open(entry.url)
            }
            #endif
        }
    }

    // MARK: - Selection helpers

    package func selectAll() {
        selectedIDs = Set(entries.map(\.id))
    }

    package func invertSelection() {
        let all = Set(entries.map(\.id))
        selectedIDs = all.subtracting(selectedIDs)
    }

    /// Select every entry whose file extension matches the currently selected item.
    package func selectByExtension() {
        guard let entry = selectedEntry else { return }
        let ext = entry.url.pathExtension.lowercased()
        selectedIDs = Set(entries.filter { $0.url.pathExtension.lowercased() == ext }.map(\.id))
    }

    // MARK: - New folder

    package func createNewFolder(name: String) async {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        let folderURL = currentURL.appendingPathComponent(trimmed)
        do {
            try await fileSystem.createDirectory(at: folderURL)
            await DebugEventLogger.shared.log(
                category: "pane", action: "new-folder",
                payload: ["path": folderURL.path]
            )
            await load()
            selectedIDs = [folderURL.path]   // FileEntry.id == url.path
        } catch {
            errorMessage = "Create folder failed: \(error.localizedDescription)"
        }
    }

    // MARK: - Command dispatch

    /// Handle pane-level commands dispatched from the global key monitor.
    /// App-level commands (copy/move/newFolder/rename/trash) are handled in ContentView.
    package func dispatch(_ command: PaneCommand) {
        switch command {
        case .selectAll:         selectAll()
        case .invertSelection:   invertSelection()
        case .selectByExtension: selectByExtension()
        case .navigateUp:        Task { await goUp() }
        case .goBack:            Task { await goBack() }
        case .goForward:         Task { await goForward() }
        case .openSelected:      openSelected()
        case .quickLook:         quickLookSelected()
        case .rename, .copyToOther, .moveToOther, .newFolder, .moveToTrash:
            break   // handled by ContentView
        }
    }

    package func quickLookSelected() {
        guard let entry = selectedEntry else { return }
        quickLook(entry)
    }

    /// Preview a file with macOS Quick Look (`qlmanage`).
    package func quickLook(_ entry: FileEntry) {
        #if os(macOS)
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/qlmanage")
        process.arguments = ["-p", entry.url.path]
        process.standardOutput = nil
        process.standardError = nil

        do {
            try process.run()
            Task {
                await DebugEventLogger.shared.log(
                    category: "pane",
                    action: "quicklook",
                    payload: ["path": entry.url.path]
                )
            }
        } catch {
            errorMessage = "Quick Look failed: \(error.localizedDescription)"
        }
        #else
        errorMessage = "Quick Look is not supported on this platform."
        #endif
    }

    package func moveToTrash(_ entry: FileEntry) async {
        do {
            try await fileSystem.moveToTrash(entry.url)
            await DebugEventLogger.shared.log(
                category: "pane",
                action: "trash",
                payload: ["path": entry.url.path]
            )
            await load()
        } catch {
            errorMessage = "Move to Trash failed: \(error.localizedDescription)"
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

    package func rename(_ entry: FileEntry, to newName: String) async {
        let trimmed = newName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, trimmed != entry.name else { return }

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
        #if os(macOS)
        let zipURL = uniqueSiblingURL(for: entry.url.deletingPathExtension().appendingPathExtension("zip"), suffix: "")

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
