import Foundation

@MainActor
final class PaneViewModel: ObservableObject {
    @Published var pathText: String
    @Published var entries: [FileEntry] = []
    @Published var selectedIDs: Set<String> = []
    @Published var isLoading = false
    @Published var errorMessage: String?

    private let fileSystem: FileSystemActor
    private var history: [URL]
    private var historyIndex: Int

    init(initialPath: String, fileSystem: FileSystemActor) {
        self.pathText = initialPath
        self.fileSystem = fileSystem
        let startURL = URL(fileURLWithPath: initialPath).standardizedFileURL
        self.history = [startURL]
        self.historyIndex = 0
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
            entries = try await fileSystem.listDirectory(currentURL)
            selectedIDs = []
            await DebugEventLogger.shared.log(
                category: "pane",
                action: "load-success",
                payload: [
                    "path": currentURL.path,
                    "items": String(entries.count)
                ]
            )
        } catch {
            errorMessage = error.localizedDescription
            entries = []
            selectedIDs = []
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

    func navigateToCurrentPathField() async {
        await navigate(to: currentURL)
    }

    func navigate(to url: URL, addToHistory: Bool = true) async {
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
}
