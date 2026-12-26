# Changelog

All notable changes to DOpus are documented in this file.
Format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/) and semantic versioning.

## [Unreleased]

## [0.9.5.1] - 2026-12-26

### Fixed
- **Right-click & inline rename in `FileListPaneView`:** extracted a dedicated observing `NameColumnCell` to bypass SwiftUI `Table` cell caching, deferred `beginContextMenuRename` until after `NSMenu` dismissal (activating the pane and selecting the row), made `PaneTableFocusAnchor` rename-aware so inactive-pane right-clicks never steal focus, and replaced the inline SwiftUI `TextField` with an AppKit `InlineRenameTextField` featuring Finder-style filename stem selection.
- **`PaneViewModel` rename stability:** paused debounced watcher reloads while `renamingID != nil` and retained selection on the renamed URL after reload.
- **UI test coverage & determinism:** added `testRightClickRenameAndCancel` (active left pane stem-preserving rename, `Esc` cancel, and inactive right pane rename) and made `testToggleHiddenFilesWithShortcut` state-agnostic (restoring the initial hidden-files preference).

## [0.9.5] - 2026-12-25

### Added (Phase B & C — Recursive Sync, Text Diff, Writable Archives & Transfer Controls)
- **Recursive Compare & Sync (`⌘D`)** with **Subfolders**, glob **Exclude** patterns (`.git`, `.DS_Store`, `*.log`), per-row inclusion checkboxes, and opt-in **Mirror (Delete Orphans)** with Trash confirmation.
- **Side-by-Side Text Diff (`⌘⌥D`)** (`TextDiffEngine` / `FileDiffSheet`) with synchronized scrolling, `Ignore Whitespace`/`Ignore Case`, `⌥↑`/`⌥↓` navigation, and binary guards.
- **Writable `.zip` & Nested Archives** (`ArchiveActor` atomic temp staging + CRC verification; `F5` add, `F7` mkdir, `F2` rename, `F8` remove inside open `.zip`; nested archive browsing).
- **Transfer Power Controls** (`TransferOptions`: streaming SHA-256 copy verification, MB/s speed limit, and sequential FIFO `OperationsQueue` mode — synced via iCloud Drive).
- **File Split & Combine** (`FileSplitService` / `FileSplitCombineSheet`): split to `.001`/`.002` + `.sha256` manifest, combine with checksum verification.

### Added (Phase A — Icon & Total Commander Ergonomics)
- Refreshed minimalist ocean-cobalt → teal dual-pane app icon (`Resources/AppIcon.icns`, `Sources/DOpusMacOS/Resources/AppIcon.png`, aligned Core Graphics fallback in `AppIcon.swift`).
- **Feed to Pane** action in `SearchUIView` loading deduplicated search results into the active pane as a live virtual listing with relative subfolder badges and deletion pruning on refresh.
- **Branch View (`⌘⇧B`)** flattening nested files recursively via `FileSystemActor.listFilesRecursively` (async, cancellable, 5,000-file cap) with an exit banner (`Esc` or `..`).
- **Directory Hotlist (`⌘J`)** quick-jump sheet uniting Favorites, MRU `RecentFoldersStore` (max 20, sandbox-safe), Quick Locations, and Mounted Volumes.
- **Interactive Command Bar (`⌘⇧L`)** collapsible shell prompt above the button bar with command history (`↑`/`↓`), `+ File` inserter, token expansion, and iCloud-synced `showCommandBar` preference.
- `BranchViewAndHotlistTests`, `TextDiffEngineTests`, and `WritableArchiveAndSplitTests` bringing the suite to **182 unit tests**.

### Added (CLI, MCP & macOS Integration)
- Bundled companion CLI (`dopus-cli` at `Contents/Helpers/dopus`) with `open`, `context`, `inspect`, `compare`, `search`, `archive`, `rename-preview`, `quicklook`, and `mcp`.
- Built-in stdio JSON-RPC 2.0 **MCP server** (`MCPServerEngine`) exposing 9 AI-agent tools backed by user-private (`0600`) Unix IPC (`DOpusIPC`).
- Selectable **SF Symbols**, **Native macOS Icons**, and cached async **Quick Look Thumbnails** (`FileIconService`).
- Bundled `DOpus.sdef` AppleScript dictionary and AppKit `MenuBarStatusController` (resolving macOS 26/27 SwiftUI `MenuBarExtra` CPU loop).
- Isolated per-pane `TableColumnsStore` and `SystemStatsReadoutView`.

### Fixed & Hardened (Pre-1.0 Review)
- Quote-aware shell escaping in `ParameterExpander` and `nullDevice` stdin + locked pre-launch cancel guards in `CommandEngineActor`, `GitStatusActor`, and `ArchiveActor`.
- POSIX `rename` for reliable `EXDEV` cross-volume moves, FIFO/symlink guards, atomic `.zip` staging, and `en_US_POSIX` `7z` parsing.
- Dedicated serial `OperationQueue` in `SearchActor` so Spotlight queries complete cleanly in headless CLI/MCP runs; 16 MB cap, 8 KB NUL binary skip, and symlink cycle guard.
- Cleared inherited `O_NONBLOCK` on accepted Unix IPC client sockets in `DOpusIPC` and added `umask(0o177)`, `getpeereid` UID check, and socket timeouts.
- Native in-process `NSScriptCommand` handlers for all 6 `DOpus.sdef` AppleScript commands.
- Moved Batch Rename shortcut from `⇧F2` to `⌘⇧R` (freeing `⇧F2` Back), switched to `Window("DOpus", id: "main")`, added independent left/right column persistence, inline error banners, octal `chmod` validation, and archive read-only guards.
- Opt-in `DOPUS_SANDBOX_MODE=1` isolation with `make e2e` (16/16), `make ui-test` (10/10), and `make sandbox-audit` (4 allowed / 4 blocked / 0 errors).
- Fixed `Makefile` signing & universal bundling of `Contents/Helpers/dopus`, cleaned `DOpusPad` entitlements/version/trash, removed stale `./DOpus.app` and unused legacy files, and expanded `Localizable.xcstrings` to **218 keys**.

## [0.9.0] - 2026-12-24

### Added
- **Batch Multi-Rename (`⌘⇧R` / context menu)** with `[N]`, `[E]`, `[C]`, `[P]` tokens, plain/regex Find & Replace, case transforms, conflict checks, cyclic swap-safe apply, and Undo.
- **Compare & Sync Panes (`⌘D`)** with optional CryptoKit SHA-256 verification, filters, Select Differences, and one-click Sync.
- **Get Info Inspector (`⌘I`)** with recursive folder sizes, `xattr`, live 3×3 POSIX `chmod` editor, Finder tags, and SHA-256 / MD5 checksum verification.
- On-demand async **Folder Size Calculation (`⇧Space`)** sortable in the Size column.

## [0.8.0] - 2026-12-23

### Added
- **Show Hidden Files (`⌘⇧.`)**, macOS **Finder Tags** dots/column/submenu, native in-process **Quick Look (`Space`)**, built-in **File Viewer (`F4`: Text / Hex / Image)**, `⌘`-drag move, multi-line command chaining, `{r:Prompt}` tokens, `make dmg`, and `DOpusPad` parity.

## [0.7.0] - 2026-12-22

### Added
- 1 MB chunked streaming copy/move with live byte progress and `Esc` cancel.
- Cross-platform `ZIPFoundation` `.zip` support, compound `.tar.*` & `7z` support, Zip Slip protection, and archive extraction actions.
- Dual-mode Search UI (Spotlight filename + recursive content search).
- **Browse Network (`⌘K`)** popover with Bonjour discovery, native NetFS mounting, share listing, and eject.
- Full `en` / `de` / `es` / `fr` localization audit.

## [0.6.1] - 2026-12-21

### Added
- Persistent editable table columns (`TableColumnsStore`) with optional **Created**, **Extension**, and **Permissions** columns.
- Fixed English localization fallback (`CFBundleDevelopmentRegion = en`).

## [0.6.0] - 2026-12-20

### Added
- Pinned `..` parent folder row, full-row context menu with **Delete Permanently…**, wired File Types & Shell Variables settings panels, and visual refresh.

## [0.5.1] - 2026-09-16

### Added
- Real-time `GitStatusActor` column badges, VoiceOver labels/hints, Shortcuts App Intents, and cleanup of experimental scaffolding.

## [0.4.0] - 2026-06-15

### Added
- File Type Matcher system, extended archive formats (`.tar*`, `.7z`), Spotlight integration, and expanded Settings panels.
