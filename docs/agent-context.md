# Agent Context Map

This page is optimized for coding agents to reduce search time.

## Primary Entry Points

- macOS app entry: `Sources/DOpusMacOS/DOpus.swift`
- macOS shell/orchestration: `Sources/DOpusMacOS/Views/ContentView.swift`
- macOS pane UI: `Sources/DOpusMacOS/Views/FileListPaneView.swift`
- macOS button bar: `Sources/DOpusMacOS/Views/ButtonBarView.swift`
- macOS settings: `Sources/DOpusMacOS/Views/SettingsView.swift`
- macOS network browser: `Sources/DOpusMacOS/Views/NetworkBrowserView.swift`, `Sources/DOpusMacOS/ViewModels/NetworkBrowserViewModel.swift`, `Sources/DOpusCore/Domain/NetworkURLHelper.swift`
- Companion CLI & MCP: `Sources/DOpusCLI/main.swift`, `Sources/DOpusCore/IPC/DOpusIPC.swift`, `Sources/DOpusCore/IPC/MCPServerEngine.swift`
- iPadOS app entry: `Sources/DOpusPad/DOpusPad.swift`
- iPadOS shell: `Sources/DOpusPad/Views/PadRootView.swift`

## Domain Actors (`Sources/DOpusCore/Domain/Actors/`)

- Filesystem & transfers: `FileSystemActor.swift`
- Command execution: `CommandEngineActor.swift`
- Archives: `ArchiveActor.swift`
- Git status: `GitStatusActor.swift`
- Search & Spotlight: `SearchActor.swift`
- Filesystem watcher: `WatcherActor.swift`

## AppleScript & Automation (`Sources/DOpusMacOS/Commands/`)

- Native `NSScriptCommand` handlers: `AppleScriptCommands.swift` (backed by `Resources/DOpus.sdef`)

## Models & Commands (`Sources/DOpusCore/`)

- Progress model: `Domain/Models/CopyProgress.swift`
- Transfer mode/policy: `Domain/Models/TransferModels.swift`
- File entry & operations: `Domain/Models/FileEntry.swift`, `Domain/Models/FileOperation.swift`
- Button slots: `Domain/Models/ButtonSlot.swift`
- Commands & expansion: `Commands/PaneCommand.swift`, `Commands/KeyBinding.swift`, `Commands/ParameterExpander.swift`
- Power features: `Domain/BatchRenameEngine.swift`, `Domain/DirectoryCompareEngine.swift`, `Domain/TextDiffEngine.swift`, `Domain/FileInspectorService.swift`, `Domain/FileSplitService.swift`
- File type rules: `Domain/FileTypes/FileTypeRule.swift`, `Domain/FileTypes/FileTypeMatcher.swift`

## Pane State & Shared Stores (`Sources/DOpusCore/ViewModels/`)

- Pane view model: `PaneViewModel.swift`
- Tabs per pane: `TabbedPane.swift`
- Operations queue: `OperationsQueue.swift`
- Favorites: `FavoritesStore.swift`
- Recent folders: `RecentFoldersStore.swift`
- Shell variables: `CoreShellVariablesStore.swift`
- File type rules: `CoreFileTypeRulesStore.swift`

## Debug and Tests

- Logger & runtime gate: `Sources/DOpusCore/Debug/AppLogger.swift`, `Sources/DOpusCore/Debug/DebugRuntime.swift`
- Debug server & event log: `Sources/DOpusCore/Debug/DebugBridgeServer.swift`, `Sources/DOpusCore/Debug/DebugEventLogger.swift`
- Test suites (`Tests/DOpusTests/`):
  - `DOpusSandboxTests.swift`
  - `DOpusIPCTests.swift`
  - `DOpusTests.swift`
  - `ArchiveActorTests.swift`
  - `BatchRenameEngineTests.swift`
  - `BranchViewAndHotlistTests.swift`
  - `ButtonBarDefaultsTests.swift`
  - `CommandEngineActorTests.swift`
  - `CoreFileTypeRulesStoreTests.swift`
  - `CoreShellVariablesStoreTests.swift`
  - `DebugRuntimeTests.swift`
  - `DirectoryCompareEngineTests.swift`
  - `FileEntryMetadataTests.swift`
  - `FileInspectorServiceTests.swift`
  - `FileTypeMatcherTests.swift`
  - `GitStatusActorTests.swift`
  - `HiddenFilesAndTagsTests.swift`
  - `LargeDirectoryPerformanceTests.swift`
  - `MCPServerEngineTests.swift`
  - `NetworkURLHelperTests.swift`
  - `OperationsQueueTests.swift`
  - `PadSharedStateTests.swift`
  - `ParameterExpanderTests.swift`
  - `ParentNavigationTests.swift`
  - `SearchActorTests.swift`
  - `TabbedPaneTests.swift`
  - `TextDiffEngineTests.swift`
  - `WritableArchiveAndSplitTests.swift`
  - `WatcherActorTests.swift`

## Expected Invariants

- Transfer direction uses Active pane as source and opposite pane as destination.
- Same-path transfer is rejected.
- Ask policy must be resolved before transfer starts.
- Build and test outside iCloud Drive (`--scratch-path ~/Library/Caches/DOpus/build` or via `Makefile` / `./scripts/run-app.sh`).
- Source changes should come with tests and docs updates.
