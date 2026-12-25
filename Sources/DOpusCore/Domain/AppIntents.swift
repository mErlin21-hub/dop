import AppIntents
import Foundation

// MARK: - App Shortcuts

/// Defines the App Shortcuts available in the Shortcuts app and Siri.
struct DOpusAppShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: CopyFilesIntent(),
            phrases: ["Copy files in \(.applicationName)", "Copy with \(.applicationName)"],
            shortTitle: "Copy Files",
            systemImageName: "doc.on.doc"
        )

        AppShortcut(
            intent: MoveFilesIntent(),
            phrases: ["Move files in \(.applicationName)", "Move with \(.applicationName)"],
            shortTitle: "Move Files",
            systemImageName: "arrow.right.doc"
        )

        AppShortcut(
            intent: DeleteFilesIntent(),
            phrases: ["Delete files in \(.applicationName)", "Delete with \(.applicationName)"],
            shortTitle: "Delete Files",
            systemImageName: "trash"
        )

        AppShortcut(
            intent: NavigateIntent(),
            phrases: ["Open folder in \(.applicationName)", "Navigate in \(.applicationName)"],
            shortTitle: "Navigate",
            systemImageName: "folder"
        )

        AppShortcut(
            intent: SearchFilesIntent(),
            phrases: ["Search files in \(.applicationName)", "Find with \(.applicationName)"],
            shortTitle: "Search Files",
            systemImageName: "magnifyingglass"
        )

        AppShortcut(
            intent: CreateArchiveIntent(),
            phrases: ["Create archive in \(.applicationName)", "Compress with \(.applicationName)"],
            shortTitle: "Create Archive",
            systemImageName: "archivebox"
        )
    }
}

// MARK: - Intent Notifications

package extension Notification.Name {
    /// Posted when a NavigateIntent requests a pane change while the app is running.
    static let dopusNavigateIntent = Notification.Name("DOpusNavigateIntent")
}

private enum IntentError: Error, CustomLocalizedStringResourceConvertible {
    case noSources
    case invalidDestination(String)
    case operationFailed(String)

    var localizedStringResource: LocalizedStringResource {
        switch self {
        case .noSources: return "No source files were provided."
        case .invalidDestination(let path): return "Invalid destination: \(path)"
        case .operationFailed(let msg): return "Operation failed: \(msg)"
        }
    }
}

// MARK: - Copy Files Intent

struct CopyFilesIntent: AppIntent {
    nonisolated static let title: LocalizedStringResource = "Copy Files"
    nonisolated static let description = IntentDescription("Copy files to a destination folder")
    nonisolated static let openAppWhenRun: Bool = false

    @Parameter(title: "Source Files", description: "Files or folders to copy")
    var sourcePaths: [String]

    @Parameter(title: "Destination Path", description: "Folder where files will be copied")
    var destinationPath: String

    nonisolated func perform() async throws -> some IntentResult & ReturnsValue<String> {
        let sources = sourcePaths.map { URL(fileURLWithPath: ($0 as NSString).expandingTildeInPath) }
        guard !sources.isEmpty else { throw IntentError.noSources }
        let destination = URL(fileURLWithPath: (destinationPath as NSString).expandingTildeInPath)

        let fileSystem = FileSystemActor()
        do {
            let stream = await fileSystem.copyItems(sources, to: destination, policy: .rename)
            for try await _ in stream {}
        } catch {
            throw IntentError.operationFailed(error.localizedDescription)
        }
        return .result(value: "Copied \(sources.count) item(s) to \(destination.lastPathComponent)")
    }
}

// MARK: - Move Files Intent

struct MoveFilesIntent: AppIntent {
    nonisolated static let title: LocalizedStringResource = "Move Files"
    nonisolated static let description = IntentDescription("Move files to a destination folder")
    nonisolated static let openAppWhenRun: Bool = false

    @Parameter(title: "Source Files", description: "Files or folders to move")
    var sourcePaths: [String]

    @Parameter(title: "Destination Path", description: "Folder where files will be moved")
    var destinationPath: String

    nonisolated func perform() async throws -> some IntentResult & ReturnsValue<String> {
        let sources = sourcePaths.map { URL(fileURLWithPath: ($0 as NSString).expandingTildeInPath) }
        guard !sources.isEmpty else { throw IntentError.noSources }
        let destination = URL(fileURLWithPath: (destinationPath as NSString).expandingTildeInPath)

        let fileSystem = FileSystemActor()
        do {
            let stream = await fileSystem.moveItems(sources, to: destination, policy: .rename)
            for try await _ in stream {}
        } catch {
            throw IntentError.operationFailed(error.localizedDescription)
        }
        return .result(value: "Moved \(sources.count) item(s) to \(destination.lastPathComponent)")
    }
}

// MARK: - Delete Files Intent

struct DeleteFilesIntent: AppIntent {
    nonisolated static let title: LocalizedStringResource = "Delete Files"
    nonisolated static let description = IntentDescription("Move files to the Trash")
    nonisolated static let openAppWhenRun: Bool = false

    @Parameter(title: "Files", description: "Files or folders to delete")
    var paths: [String]

    nonisolated func perform() async throws -> some IntentResult & ReturnsValue<String> {
        let urls = paths.map { URL(fileURLWithPath: ($0 as NSString).expandingTildeInPath) }
        guard !urls.isEmpty else { throw IntentError.noSources }

        let fileSystem = FileSystemActor()
        var trashed = 0
        for url in urls {
            do {
                try await fileSystem.moveToTrash(url)
                trashed += 1
            } catch {
                throw IntentError.operationFailed("\(url.lastPathComponent): \(error.localizedDescription)")
            }
        }
        return .result(value: "Moved \(trashed) item(s) to Trash")
    }
}

// MARK: - Navigate Intent

struct NavigateIntent: AppIntent {
    nonisolated static let title: LocalizedStringResource = "Navigate"
    nonisolated static let description = IntentDescription("Open a folder in DOpus")
    nonisolated static let openAppWhenRun: Bool = true

    @Parameter(title: "Path", description: "Folder to open")
    var path: String

    @Parameter(title: "Pane", description: "Target pane", default: .left)
    var pane: PaneChoice

    nonisolated func perform() async throws -> some IntentResult & ReturnsValue<String> {
        let url = URL(fileURLWithPath: (path as NSString).expandingTildeInPath)
        var isDir: ObjCBool = false
        guard FileManager.default.fileExists(atPath: url.path, isDirectory: &isDir), isDir.boolValue else {
            throw IntentError.invalidDestination(path)
        }

        // Persist so the target pane restores this path; also notify a running app.
        UserDefaults.standard.set(url.path, forKey: "pane.\(pane.rawValue).path")
        await MainActor.run {
            NotificationCenter.default.post(
                name: .dopusNavigateIntent,
                object: nil,
                userInfo: ["path": url.path, "pane": pane.rawValue]
            )
        }
        return .result(value: "Opened \(url.lastPathComponent) in \(pane.rawValue) pane")
    }
}

enum PaneChoice: String, AppEnum {
    case left
    case right

    static let typeDisplayRepresentation = TypeDisplayRepresentation(name: "Pane")
    static let caseDisplayRepresentations: [PaneChoice: DisplayRepresentation] = [
        .left: "Left",
        .right: "Right"
    ]
}

// MARK: - Search Files Intent

struct SearchFilesIntent: AppIntent {
    nonisolated static let title: LocalizedStringResource = "Search Files"
    nonisolated static let description = IntentDescription("Search for files with Spotlight")
    nonisolated static let openAppWhenRun: Bool = false

    @Parameter(title: "Query", description: "Search term")
    var query: String

    @Parameter(title: "Scope", description: "Folder to search in", default: "~")
    var scope: String

    nonisolated func perform() async throws -> some IntentResult & ReturnsValue<[String]> {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            throw IntentError.operationFailed("Search query cannot be empty.")
        }
        let scopePath = (scope as NSString).expandingTildeInPath
        let scopeURL = URL(fileURLWithPath: scopePath)

        let search = SearchActor()
        var results: [String] = []
        do {
            for try await entry in search.searchSpotlight(query: trimmed, in: scopeURL) {
                results.append(entry.url.path)
                if results.count >= 50 { break }
            }
        } catch is CancellationError {
            // Partial results are acceptable.
        } catch {
            throw IntentError.operationFailed(error.localizedDescription)
        }
        return .result(value: results)
    }
}

// MARK: - Create Archive Intent

struct CreateArchiveIntent: AppIntent {
    nonisolated static let title: LocalizedStringResource = "Create Archive"
    nonisolated static let description = IntentDescription("Create a zip archive from files")
    nonisolated static let openAppWhenRun: Bool = false

    @Parameter(title: "Source Files", description: "Files or folders to archive")
    var sourcePaths: [String]

    @Parameter(title: "Destination", description: "Path for the new archive (.zip)")
    var destination: String

    nonisolated func perform() async throws -> some IntentResult & ReturnsValue<String> {
        let sources = sourcePaths.map { URL(fileURLWithPath: ($0 as NSString).expandingTildeInPath) }
        guard !sources.isEmpty else { throw IntentError.noSources }
        let destinationURL = URL(fileURLWithPath: (destination as NSString).expandingTildeInPath)

        let archive = ArchiveActor()
        do {
            try await archive.create(at: destinationURL, format: .zip, from: sources)
        } catch {
            throw IntentError.operationFailed(error.localizedDescription)
        }
        return .result(value: "Created archive \(destinationURL.lastPathComponent)")
    }
}

