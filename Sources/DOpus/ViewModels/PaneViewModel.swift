import Foundation

@MainActor
final class PaneViewModel: ObservableObject {
    @Published var pathText: String
    @Published var entries: [FileEntry] = []
    @Published var selectedIDs: Set<String> = []
    @Published var isLoading = false
    @Published var errorMessage: String?

    private let fileSystem: FileSystemActor

    init(initialPath: String, fileSystem: FileSystemActor) {
        self.pathText = initialPath
        self.fileSystem = fileSystem
    }

    var currentURL: URL {
        URL(fileURLWithPath: pathText).standardizedFileURL
    }

    func load() async {
        isLoading = true
        errorMessage = nil
        defer { isLoading = false }

        do {
            entries = try await fileSystem.listDirectory(currentURL)
            selectedIDs = []
        } catch {
            errorMessage = error.localizedDescription
            entries = []
            selectedIDs = []
        }
    }

    func selectedURLs() -> [URL] {
        entries
            .filter { selectedIDs.contains($0.id) }
            .map(\.url)
    }
}
