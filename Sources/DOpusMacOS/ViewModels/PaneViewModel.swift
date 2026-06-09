import AppKit
import Foundation
import SwiftUI

@MainActor
final class PaneViewModel: ObservableObject {
    @Published var pathText: String
    @Published var pathSuggestions: [String] = []
    @Published var entries: [FileEntry] = []
    @Published var selectedIDs: Set<String> = []
    @Published var isLoading = false
    @Published var errorMessage: String?

    // Sort & filter (persisted per pane, survive navigation)
    @Published var quickFilter: String = ""
    @Published var sortDescriptors: [KeyPathComparator<FileEntry>] = [KeyPathComparator(\.name, order: .forward)]

    @AppStorage("settings.foldersFirst") private var foldersFirst: Bool = true

    // Inline rename
    @Published var renamingID: String? = nil
    @Published var renameText: String = ""

    private var previousSelectionSnapshot: Set<String> = []
    let paneLabel: String

    private let fileSystem: FileSystemActor
    private let fileManager = FileManager.default
    private var history: [URL]
    private var historyIndex: Int

    private let watcher = WatcherActor()
    private var reloadDebounceTask: Task<Void, Never>?

    init(initialPath: String, fileSystem: FileSystemActor, paneLabel: String = "") {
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

    func saveSortState() {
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

    var currentURL: URL {
        URL(fileURLWithPath: pathText).standardizedFileURL
    }

    var canGoBack: Bool {
        historyIndex > 0
    }

    var canGoForward: Bool {
        historyIndex < history.count - 1
    }

    var selectedByteCount: Int64 {
        entries
            .filter { selectedIDs.contains($0.id) && !$0.isDirectory }
            .reduce(0) { $0 + $1.size }
    }

    var folderCount: Int {
        entries.filter(\.isDirectory).count
    }

    var fileCount: Int {
        entries.filter { !$0.isDirectory }.count
    }

    var totalFileByteCount: Int64 {
        entries.filter { !$0.isDirectory }.reduce(0) { $0 + $1.size }
    }

    func load() async {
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

    /// Debounced reload: coalesces rapid filesystem events into a single `load()` call.
    private func scheduleReload() {
        reloadDebounceTask?.cancel()
        reloadDebounceTask = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(350))
            guard !Task.isCancelled else { return }
            await self?.load()
        }
    }

    func navigateToCurrentPathField() async {
        await navigate(to: currentURL)
    }

    func computePathSuggestions() {
        let text = pathText
        Task {
            let results = await fileSystem.pathCompletions(for: text)
            pathSuggestions = results
        }
    }

    func clearPathSuggestions() {
        pathSuggestions = []
    }

    // MARK: - Filtered + sorted view of entries

    var displayedEntries: [FileEntry] {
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

    func startInlineRename(_ entry: FileEntry) {
        renamingID = entry.id
        renameText = entry.name
    }

    func cancelInlineRename() {
        renamingID = nil
        renameText = ""
    }

    func commitInlineRename() async {
        guard let id = renamingID,
              let entry = entries.first(where: { $0.id == id }) else {
            cancelInlineRename(); return
        }
        let name = renameText
        cancelInlineRename()
        await rename(entry, to: name)
    }

    func navigate(to url: URL, addToHistory: Bool = true) async {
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

    func goBack() async {
        guard canGoBack else { return }
        historyIndex -= 1
        pathText = history[historyIndex].path
        await DebugEventLogger.shared.log(category: "pane", action: "back", payload: ["path": pathText])
        await load()
    }

    func goForward() async {
        guard canGoForward else { return }
        historyIndex += 1
        pathText = history[historyIndex].path
        await DebugEventLogger.shared.log(category: "pane", action: "forward", payload: ["path": pathText])
        await load()
    }

    func goUp() async {
        let parent = currentURL.deletingLastPathComponent()
        guard parent.path != currentURL.path else { return }
        await DebugEventLogger.shared.log(category: "pane", action: "up", payload: ["from": currentURL.path, "to": parent.path])
        await navigate(to: parent)
    }

    func openEntryIfDirectory(_ entry: FileEntry) async {
        guard entry.isDirectory else { return }
        await navigate(to: entry.url)
    }

    func selectedURLs() -> [URL] {
        entries
            .filter { selectedIDs.contains($0.id) }
            .map(\.url)
    }

    var selectedEntry: FileEntry? {
        guard let id = selectedIDs.first else { return nil }
        return entries.first(where: { $0.id == id })
    }

    func openSelectedIfDirectory() {
        guard let entry = selectedEntry, entry.isDirectory else { return }
        Task { await openEntryIfDirectory(entry) }
    }

    /// Open selected item: navigate into a folder, or launch a file with the default app.
    func openSelected() {
        guard let entry = selectedEntry else { return }
        if entry.isDirectory {
            Task { await openEntryIfDirectory(entry) }
        } else {
            NSWorkspace.shared.open(entry.url)
        }
    }

    // MARK: - Selection helpers

    func selectAll() {
        selectedIDs = Set(entries.map(\.id))
    }

    func invertSelection() {
        let all = Set(entries.map(\.id))
        selectedIDs = all.subtracting(selectedIDs)
    }

    /// Select every entry whose file extension matches the currently selected item.
    func selectByExtension() {
        guard let entry = selectedEntry else { return }
        let ext = entry.url.pathExtension.lowercased()
        selectedIDs = Set(entries.filter { $0.url.pathExtension.lowercased() == ext }.map(\.id))
    }

    // MARK: - New folder

    func createNewFolder(name: String) async {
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
    func dispatch(_ command: PaneCommand) {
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

    func quickLookSelected() {
        guard let entry = selectedEntry else { return }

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
    }

    func moveToTrash(_ entry: FileEntry) async {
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

    func rename(_ entry: FileEntry, to newName: String) async {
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

    func duplicate(_ entry: FileEntry) async {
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

    func compress(_ entry: FileEntry) async {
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

    func logSelectionIfChanged(label: String) {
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
