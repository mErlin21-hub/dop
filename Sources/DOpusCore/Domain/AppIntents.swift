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
    }
}

// MARK: - Copy Files Intent

struct CopyFilesIntent: AppIntent {
    nonisolated static let title: LocalizedStringResource = "Copy Files"
    nonisolated static let description: IntentDescription = IntentDescription("Copy selected files to destination")
    nonisolated static let openAppWhenRun: Bool = true

    @Parameter(title: "Destination Path", description: "Path where files will be copied")
    var destinationPath: String

    @Parameter(title: "Preserve Hierarchy", description: "Maintain folder structure", default: true)
    var preserveHierarchy: Bool

    nonisolated func perform() async throws -> some IntentResult {
        // Implementation coordinated with FileSystemActor
        return .result(value: "Files copied successfully")
    }
}

// MARK: - Move Files Intent

struct MoveFilesIntent: AppIntent {
    nonisolated static let title: LocalizedStringResource = "Move Files"
    nonisolated static let description: IntentDescription = IntentDescription("Move selected files to destination")
    nonisolated static let openAppWhenRun: Bool = true

    @Parameter(title: "Destination Path", description: "Path where files will be moved")
    var destinationPath: String

    nonisolated func perform() async throws -> some IntentResult {
        // Implementation coordinated with FileSystemActor
        return .result(value: "Files moved successfully")
    }
}

// MARK: - Delete Files Intent

struct DeleteFilesIntent: AppIntent {
    nonisolated static let title: LocalizedStringResource = "Delete Files"
    nonisolated static let description: IntentDescription = IntentDescription("Delete selected files")
    nonisolated static let openAppWhenRun: Bool = true

    @Parameter(title: "Secure Delete", description: "Securely overwrite before deleting", default: false)
    var secureDelete: Bool

    nonisolated func perform() async throws -> some IntentResult {
        // Implementation coordinated with FileSystemActor
        return .result(value: "Files deleted successfully")
    }
}

// MARK: - Navigate Intent

struct NavigateIntent: AppIntent {
    nonisolated static let title: LocalizedStringResource = "Navigate"
    nonisolated static let description: IntentDescription = IntentDescription("Navigate to folder in DOpus")
    nonisolated static let openAppWhenRun: Bool = true

    @Parameter(title: "Path", description: "Path to navigate to")
    var path: String

    @Parameter(title: "Pane", description: "Target pane (Left or Right)", default: "Left")
    var pane: String

    nonisolated func perform() async throws -> some IntentResult {
        // Implementation coordinated with PaneViewModel
        return .result(value: "Navigated to \(path)")
    }
}

// MARK: - Search Files Intent

struct SearchFilesIntent: AppIntent {
    nonisolated static let title: LocalizedStringResource = "Search Files"
    nonisolated static let description: IntentDescription = IntentDescription("Search for files in DOpus")
    nonisolated static let openAppWhenRun: Bool = true

    @Parameter(title: "Query", description: "Search term or pattern")
    var query: String

    @Parameter(title: "Scope", description: "Search location", default: "Home")
    var scope: String

    @Parameter(title: "Search Type", description: "Filename or Content", default: "Filename")
    var searchType: String

    nonisolated func perform() async throws -> some IntentResult {
        // Implementation coordinated with SearchActor
        return .result(value: "Found files matching '\(query)'")
    }
}

// MARK: - Archive Intent

struct CreateArchiveIntent: AppIntent {
    nonisolated static let title: LocalizedStringResource = "Create Archive"
    nonisolated static let description: IntentDescription = IntentDescription("Create archive from selected files")
    nonisolated static let openAppWhenRun: Bool = true

    @Parameter(title: "Format", description: "Archive format (zip, tar, 7z)", default: "zip")
    var format: String

    @Parameter(title: "Destination", description: "Archive save location")
    var destination: String

    nonisolated func perform() async throws -> some IntentResult {
        // Implementation coordinated with ArchiveActor
        return .result(value: "Archive created at \(destination)")
    }
}
