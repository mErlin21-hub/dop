# Architecture

DOpus is structured as a three-target SwiftPM package (`Package.swift`, Swift 6 language mode):

- `Sources/DOpusCore` — shared cross-platform domain library (no AppKit/UIKit dependency)
- `Sources/DOpusMacOS` — macOS SwiftUI application (`DOpus`)
- `Sources/DOpusPad` — iOS/iPadOS SwiftUI application (`DOpusPad`)

## Shared Core (`Sources/DOpusCore`)

### Domain Actors

- `Sources/DOpusCore/Domain/Actors/FileSystemActor.swift` — async directory listing, copy, move, rename, delete/trash, conflict policies, progress emission
- `Sources/DOpusCore/Domain/Actors/CommandEngineActor.swift` — executes pane commands, shell templates (with `ParameterExpander`), and navigation actions
- `Sources/DOpusCore/Domain/Actors/ArchiveActor.swift` — archive listing, selective extraction, and creation (ZIP via `ZIPFoundation`; `.tar*` and `.7z` via system tools on macOS)
- `Sources/DOpusCore/Domain/Actors/GitStatusActor.swift` — batched `git status --porcelain=v1 -z` and repo-root mapping
- `Sources/DOpusCore/Domain/Actors/SearchActor.swift` — recursive content search (literal/regex, binary skip, 16 MB cap) and Spotlight (`NSMetadataQuery` on dedicated serial `OperationQueue`) integration
- `Sources/DOpusCore/Domain/Actors/WatcherActor.swift` — filesystem change monitoring

### Models, Commands, and Services

- Models: `FileEntry`, `CopyProgress`, `TransferModels` (`TransferMode`, `ConflictPolicy`), `FileOperation`, `ButtonSlot`, `UserCommand`
- Commands: `PaneCommand`, `KeyBinding`, `ParameterExpander`
- Engines: `BatchRenameEngine`, `DirectoryCompareEngine`, `TextDiffEngine`, `FileInspectorService`, `FileSplitService`, `FileTypeMatcher`
- Automation, IPC & sync: `AppIntents`, `SettingsSyncService`, `DOpusIPC`, `MCPServerEngine`, `DOpusSandbox`

### Shared View Models and Stores

- `Sources/DOpusCore/ViewModels/PaneViewModel.swift` — per-pane navigation, history, selection, sort, filter, Git status, inline rename
- `Sources/DOpusCore/ViewModels/TabbedPane.swift` — per-pane tab management wrapping `PaneViewModel` instances
- `Sources/DOpusCore/ViewModels/OperationsQueue.swift` — active/completed file and shell operation tracking
- `Sources/DOpusCore/ViewModels/FavoritesStore.swift` — persisted favorite paths
- `Sources/DOpusCore/ViewModels/RecentFoldersStore.swift` — MRU recently visited folders (max 20) for Directory Hotlist (`⌘J`)
- `Sources/DOpusCore/ViewModels/CoreShellVariablesStore.swift` — persisted `{v:name}` shell variables (shared by macOS and iPadOS)
- `Sources/DOpusCore/ViewModels/CoreFileTypeRulesStore.swift` — persisted file type rules

### Debug and Logging Infrastructure

- `Sources/DOpusCore/Debug/AppLogger.swift` — `os.Logger` subsystem categories (`com.rvandlik.dopus`)
- `Sources/DOpusCore/Debug/DebugRuntime.swift` — compile-time and environment gating (always disabled in Release builds)
- `Sources/DOpusCore/Debug/DebugEventLogger.swift` — structured JSONL event logging (debug builds with `DOPUS_DEBUG=1`)
- `Sources/DOpusCore/Debug/DebugBridgeServer.swift` — local TCP debug bridge on `127.0.0.1:8787` (debug only)

## macOS Application (`Sources/DOpusMacOS`)

- Entry point & metadata: `DOpus.swift`, `AppIcon.swift`, `AppVersion.swift`
- Shell & views: `ContentView.swift`, `FileListPaneView.swift`, `TabBarView.swift`, `FavoritesSidebarView.swift`, `DirectoryHotlistView.swift`, `CommandPromptBarView.swift`, `FileDiffSheet.swift`, `FileSplitCombineSheet.swift`, `ButtonBarView.swift`, `ButtonSlotEditSheet.swift`, `CompactOperationStrip.swift`, `OperationsDrawer.swift`, `DriveStripView.swift`, `GitStatusView.swift`, `SearchUIView.swift`, `NetworkBrowserView.swift`, `BatchRenameSheet.swift`, `CompareSyncSheet.swift`, `FileInspectorSheet.swift`, `FileViewerSheet.swift`, `QuickLookController.swift`, `SettingsView.swift`, `HelpView.swift`
- macOS view models & bindings: `ButtonBarStore.swift`, `TableColumnsStore.swift`, `FileIconService.swift`, `MenuBarStatusController.swift`, `NetworkBrowserViewModel.swift`, `SystemStatsViewModel.swift`, `Commands/AppleScriptCommands.swift`, `Commands/KeyBindingsStore.swift`, `Commands/KeyBinding+macOS.swift`, `Commands/PaneCommand+macOS.swift`

## Companion CLI (`Sources/DOpusCLI`)

- `Sources/DOpusCLI/main.swift` — bundled helper (`Contents/Helpers/dopus`) offering `open`, `context`, `inspect`, `compare`, `search`, `archive`, `rename-preview`, `quicklook`, and `mcp`

## iPadOS / iOS Application (`Sources/DOpusPad`)

- Entry point: `DOpusPad.swift`
- Platform bridges: `Platform/BookmarkStore.swift`
- Adaptive UI: `Views/PadRootView.swift`, `Views/PadPaneView.swift`

## Data Flow

1. User interacts with pane UI, tabs, keyboard shortcuts, or the button bar.
2. `ContentView` (macOS) or `PadRootView` (iPadOS) resolves active/opposite pane direction and command context.
3. Operations execute asynchronously through `DOpusCore` actors (`FileSystemActor`, `CommandEngineActor`, `ArchiveActor`, `SearchActor`, `GitStatusActor`).
4. Progress, output lines, and completion events update `OperationsQueue` and pane view models.
5. `SettingsSyncService` persists and syncs supported preferences via iCloud Drive; debug events log through `AppLogger` / `DebugEventLogger` when enabled.
