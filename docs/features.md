# Built Features (Current)

## Phase B & C — Recursive Sync, Text Diff, Writable `.zip` & Transfer Power Controls

- **Recursive Compare & Sync (`⌘D`)**: Optional **Subfolders** traversal with glob **Exclude** patterns (`.git`, `.DS_Store`, `*.log`), per-row inclusion checkboxes, SHA-256 verification, and opt-in **Mirror (Delete Orphans)** with explicit Trash confirmation (`DirectoryCompareEngine`, `CompareSyncSheet`).
- **Side-by-Side Text Diff (`⌘⌥D` / Compare `Diff` button)**: Aligned line-level diff viewer (`TextDiffEngine`, `FileDiffSheet`) using Swift `CollectionDifference`, synchronized scrolling, `Ignore Whitespace` / `Ignore Case` toggles, `⌥↑`/`⌥↓` diff navigation, and binary/size guards.
- **Writable `.zip` & Nested Archives**: Atomic staged `.zip` `addEntries`, `createFolder`, `renameEntry`, and `removeEntries` via `ZIPFoundation` with Zip Slip protection and CRC verification; nested archive browsing via auto-cleaned disposable temp dirs (`ArchiveActor`, `PaneViewModel`).
- **Transfer Power Controls**: Optional **Verify SHA-256 checksum after copy** (on-the-fly streaming hash), **Speed limit (MB/s)** throttling (`FileSystemActor.TransferOptions`), and **Queue transfers sequentially** FIFO mode (`OperationsQueue.enqueue`), all synced via iCloud Drive.
- **File Split & Combine**: Context menu **Split / Combine…** (`FileSplitService`, `FileSplitCombineSheet`) splitting files into `.001`/`.002` parts with `.sha256` manifests and recombining with integrity verification.

## Phase A — Refreshed Icon & Total Commander Ergonomics (Pre-1.0)

- **Refreshed Minimalist App Icon**: New cobalt → teal frosted dual-pane squircle (`Sources/DOpusMacOS/Resources/AppIcon.png` and `Resources/AppIcon.icns`) with transparent rounded margins and aligned Core Graphics fallback (`AppIcon.swift`).
- **Feed Search Results to Pane**: **Feed to Pane** button in `SearchUIView` loads deduplicated search hits into the active pane as a live virtual listing (`F5`/`F6`/`⌘⇧R`/`F8`/Quick Look), showing relative subfolder paths and surviving refreshes by pruning deleted entries.
- **Branch View (`⌘⇧B`)**: Recursively flattens nested files (capped at 5,000, async & cancellable) into the active pane with relative path badges and an **Exit** banner (`Esc` or `..` returns to base directory).
- **Directory Hotlist (`⌘J`)**: Keyboard-first quick-jump modal (`DirectoryHotlistView`) uniting **Favorites**, **Recent Folders** (`RecentFoldersStore`, MRU 20), **Quick Locations**, and **Mounted Volumes**.
- **Interactive Command Bar (`⌘⇧L`)**: Collapsible single-row shell prompt (`CommandPromptBarView`) above the button bar with command history (`↑`/`↓`), **`+ File`** token inserter, and streaming output in `OperationsDrawer` (synced via `SyncedSettings.showCommandBar`).

## Deep macOS Integration & AI-Agent MCP Server (0.9.5)

- **Companion CLI (`dopus-cli`)**: Bundled at `DOpus.app/Contents/Helpers/dopus` (link via `make install-cli`) with `open`, `context`, `inspect`, `compare`, `search`, `archive`, `rename-preview`, `quicklook`, and `mcp`.
- **Built-in MCP Server (`dopus mcp`)**: Stdio JSON-RPC 2.0 server (`MCPServerEngine`) exposing 9 tools (`dopus_get_context`, `dopus_navigate`, `dopus_compare`, `dopus_search`, `dopus_inspect`, `dopus_archive`, `dopus_batch_rename_preview`, `dopus_transfer`, `dopus_quicklook`) backed by a user-private (`0600`) Unix domain socket (`~/Library/Caches/DOpus/dopus.sock`, `DOpusIPCServer` / `DOpusIPCClient`).
- **Native File Icons & Quick Look Thumbnails**: Selectable **SF Symbols**, **Native macOS Icons**, or cached async **Quick Look Thumbnails** in **Settings → Appearance** (`FileIconService`, synced via iCloud).
- **Native AppleScript Handlers (`DOpus.sdef`) & Optional Menu Bar Extra**: Ships `Contents/Resources/DOpus.sdef` (`NSAppleScriptEnabled`) backed by in-process `NSScriptCommand` handlers (`AppleScriptCommands.swift`), plus an opt-in menu bar icon (**Settings → General → Show DOpus in menu bar**) for quick access to Favorites, Network, and the main window.

## Commander Power Features (0.9.0)

- **Batch Multi-Rename (`⌘⇧R` / Context Menu)**: Pattern tokens (`[N]`, `[E]`, `[C]`, `[P]`), plain/regex Find & Replace, prefix/suffix, extension override, case transforms, counter controls, live preview with conflict detection, two-phase swap-safe apply, and Undo (`BatchRenameEngine` / `BatchRenameSheet`).
- **Compare & Sync Panes (`⌘D` / Toolbar)**: Side-by-side comparison (`Left Only`, `Right Only`, `Newer`, `Different`, `Identical`) with optional `CryptoKit` SHA-256 verification, filters, Select Differences in Panes, and one-click Sync Left↔Right (`DirectoryCompareEngine` / `CompareSyncSheet`).
- **Get Info Inspector (`⌘I`)**: Full metadata, recursive folder sizes, symlink targets, extended attributes (`xattr`), live 3×3 POSIX `chmod` editor, interactive Finder tags, and streaming `CryptoKit` SHA-256 / MD5 checksums with hash verification (`FileInspectorService` / `FileInspectorSheet`).
- **Folder Size Calculation (`⇧Space` / Context Menu)**: On-demand async folder sizes rendered and sortable directly inside the `Size` column (`FileEntry.effectiveSize`).

## Power-User Polish, Packaging & iPad Parity (0.8.0)

- **Show Hidden Files (`⌘⇧.`)**: Toggle dotfiles from the View menu, **Settings → General**, or synced `settings.showHiddenFiles`.
- **macOS Finder Tags**: Displays coloured tag dots next to filenames, adds an optional hidden-by-default **Tags** column, and adds a single/multi-select **Tags** submenu in the context menu (`Red`, `Orange`, `Yellow`, `Green`, `Blue`, `Purple`, `Gray`, `Clear Tags`).
- **Native Quick Look Panel (`Space`) & Built-in File Viewer (`F4`)**: `QuickLookController` wraps in-process `QLPreviewPanel` with live multi-selection updates; `FileViewerSheet` provides **Text** (up to 2 MB), **Hex** (up to 256 KB), and **Image** previews.
- **Modifier Drop**: Holding **`⌘`** while dropping moves files instead of copying.
- **Command Chaining & Interactive Prompts**: Multi-line `TextEditor` in Button Bar edit sheet runs commands sequentially (stopping on first failure), and `{r}` / `{r:Prompt}` prompts the user before running.
- **Release Packaging**: `make dmg` builds a compressed `UDZO` disk image staged with `/Applications`; `.github/workflows/release.yml` publishes DMGs automatically on `v*` tags.
- **DOpusPad Parity**: Touch-friendly horizontal button bar (`PadButtonBarView`), live transfer progress bar + operations sheet (`PadOperationsBar` / `PadOperationsSheet`), safe conflict policy fallback, and live `dopusNavigateIntent` handling.
- **Performance Validation**: Added `LargeDirectoryPerformanceTests` verifying 10,000-file directory listings complete well within budget.

## Reliability, Archives, Search & Localization (0.7.0)

- **Streaming Byte-Level Transfers**: `FileSystemActor` performs 1 MB chunked streaming copies off the actor executor with `copyfile` metadata preservation, atomic overwrite staging, symlink & `EXDEV` cross-volume move handling, `Esc` cancellation, and live `MB / MB` + `%` progress in `CompactOperationStrip` and `OperationsDrawer`.
- **Pane, Tab & Keyboard Fixes**: Reactive `TabbedPane` child change forwarding (live tab titles & bookmark paths), proper `closeTab`/`newTab` archive handling, deterministic `selectedEntry`, `quickFilter`-safe selection pruning, `Tab` focus handoff, all 40 `F1–F10` / `⇧`/`⌥`/`⌃` button bar shortcuts, reserved-shortcut protection, and strict main-window/modal event isolation.
- **Archives (`ZIPFoundation` + Extraction UI)**: Cross-platform `ZIPFoundation` `.zip` creation/listing/extraction with Zip Slip protection, selective extraction, compound `.tar.*` and `7z -slt` support with deadlock-free async pipe draining, `F5` extraction from archive panes, and context menu **Browse Archive**, **Extract to Other Pane**, and **Extract Here** actions.
- **Dual-Mode Search UI**: Segmented **Filename (Spotlight)** / **Content** mode picker with live streaming results, Cancel button, `"No matches found"` state, and click-to-select navigation.
- **Browse Network Toolbar Button (`⌘K`)**: Top toolbar `network` popover (`NetworkBrowserView` / `NetworkBrowserViewModel`) with mounted network share listing & eject, Bonjour LAN discovery (`_smb._tcp`, `_afpovertcp._tcp`, `_webdav._tcp`), recent servers, and native `NetFS` Connect to Server mounting directly into the active pane.
- **Core Hardening**: `GitStatusActor` NUL-delimited `status --porcelain=v1 -z` (with `Settings → General` **Show Git status badges** toggle), single-pass `ParameterExpander` with `{~}` and double-quote escaping, iterative $O(N \cdot M)$ `FileTypeMatcher` globbing, `FileSystemActor` UTType resolution & symlink-directory detection, and iCloud sync for `showGitStatus`, `keyBindings`, and `tableColumnCustomization`.
- **Full Localization Audit**: Expanded `Localizable.xcstrings` across `en`, `de`, `es`, and `fr` covering menus, toolbars, columns, context menus, dialogs (`String(localized:)`), settings, button bar editor, search, operations, and help headers.

## Editable Columns & Locale Fix (0.6.1)

- **English Localization Fallback Fix**: Added `CFBundleDevelopmentRegion = en`, `CFBundleLocalizations`, and `Contents/Resources/en.lproj` creation in `Makefile` so macOS never falls back to German (`de.lproj`) on `en-*` / other locales.
- **Persistent Editable Table Columns**: Added `TableColumnsStore` supporting native right-click column header show/hide, header drag-to-reorder, divider resizing, and **Settings → Appearance** toggles + reset.
- **Optional Columns**: Added hidden-by-default **Created**, **Extension**, and **Permissions** (`rwxr-xr-x`) columns backed by `FileEntry` / `FileSystemActor` with sort persistence.

## macOS Refresh & UX Polish (0.6.0)

- **New macOS App Icon**: Bundled dual-pane glass squircle (`Sources/DOpusMacOS/Resources/AppIcon.png` and `Resources/AppIcon.icns`) with Core Graphics fallback.
- **Visual Refresh**: Unified pane cards with active top accent bar, Finder-blue folders, color-coded file-type icons, rounded button bar keycaps, SF Symbol drive/status bar, and refined tabs & favorites sidebar.
- **Parent Folder Row (`..`)**: Pinned at index 0 of directory and archive views (omitted at `/`), excluded from sorting/filtering/counts/mutations, with smart exit selection.
- **Full-Row Context Menu & Permanent Delete**: Row-wide `Table` context menu (single & multi-selection) adding `Delete Permanently…` with irreversible confirmation alongside `Move to Trash`.
- **Wired Settings & Zero Warnings**: File Types rule builder (`FileTypeMatcher` open dispatch), `{v:name}` environment variables editor, iCloud sync of both stores, unused sandbox entitlements removed, zero Swift 6 compiler warnings, and 81 passing tests.

## Phase 4: Integration (0.5.1)

This release integrates the Phase 4 features that are actually wired into the app
and removes experimental scaffolding that was never connected.

### Git Status Integration

Real-time Git status indicators in file listings.

- **GitStatusActor**: Async Git status queries via `/usr/bin/git` (`package actor`)
- **Repository Root Mapping**: Uses `git rev-parse --show-toplevel` to map repo-relative paths correctly
- **Status Types**: Untracked, Modified, Staged, Unmodified, Conflicted, Ignored, Deleted, Renamed, TypeChanged
- **Git Column**: Dedicated column per pane showing a color-coded `GitStatusBadge`
- **Batch Queries**: Single `git status --porcelain` per directory, applied on load (toggle via `settings.showGitStatus`)
- **Graceful Degradation**: Non-Git directories and archives simply show no status

### Accessibility

VoiceOver labels and hints applied directly to the file list UI.

- **Row Labels**: Each file row exposes a combined accessibility label (name, kind, size) and a hint
- **Pane Labels**: Each pane container exposes a descriptive label and hint
- **Standard Shortcuts**: macOS file manager keyboard shortcuts throughout

### Quick Look

Unified in-process preview path for the selected file(s).

- **Single Entry Point**: `QuickLookController` wraps native `QLPreviewPanel` and updates live with selection changes
- **Space Bar Activation**: Press Space (or F3) to preview the selection

### Shortcuts & Siri (App Intents)

Functional App Intents callable from the Shortcuts app and Siri.

- **Copy / Move Files**: Take source paths + destination; drive `FileSystemActor.copyItems` / `moveItems`
- **Delete Files**: Move paths to Trash via `FileSystemActor.moveToTrash`
- **Navigate**: Validates a folder, focuses the target pane and navigates the running app (via notification)
- **Search Files**: Runs a real Spotlight search through `SearchActor.searchSpotlight`, returns matching paths
- **Create Archive**: Creates a `.zip` via `ArchiveActor.create` (other formats reserved for future work)

### Removed Experimental Code

The following unconnected scaffolding from the initial 0.5.0 drop was removed:

- Metal-backed file list renderer (the SwiftUI `Table` handles current scale)
- Quick Look panel controller (replaced by the unified `qlmanage` path)
- iCloud configuration sync manager (never wired in)
- Accessibility helper (replaced by direct accessibility modifiers)

## Phase 5B: iPadOS Parity Wave (In Progress)

Recent iPad-focused work brings the iOS/iPadOS app significantly closer to macOS behavior.

- **Startup Access Reliability**
  - Folder onboarding now has a native picker path and an app-local folder fallback.
  - Security-scoped bookmark restore has a safe fallback to app Documents when restore fails.

- **Adaptive iPad UI Parity**
  - Tab strip per pane and adaptive favorites sidebar.
  - Touch-first command bar actions (copy/move/select/invert/rename/new folder/trash/up).
  - Git status badges in pane rows.
  - Content-search sheet integrated with `SearchActor`.
  - Drag and drop copy between panes.

- **Settings Parity Expansion**
  - iPad settings now expose shell variables and file type rules editors backed by shared core stores.

- **Archive Support on iPadOS**
  - ZIP list, selective extract, and create operations are now available through a cross-platform implementation.

## Phase 3: Advanced Features (0.4.0)

### File Type Matcher System

Custom file type rules enable powerful file handling automation.

- **FileTypeRule**: Define rules with conditions (UTType, filename glob, size range, date range) and actions
- **Condition Types**: Match by content type, filename pattern (*.pdf), extension, file size, or modification date
- **Actions**: Open with specific app, run custom command, show Quick Look, or treat as archive
- **Priority System**: Rules evaluated top-to-bottom; custom rules override defaults
- **Archive Detection**: Automatic `.zip`, `.tar`, `.7z` detection with custom type matching
- **Persistent Configuration**: Rules stored in UserDefaults (`settings.fileTypeRules`) and synced via iCloud Drive (`SettingsSyncService`)
- **macOS Open Dispatch**: Opening a file via double-click, Return, or context menu evaluates `FileTypeMatcher` rules in priority order (`openWith`, `runCommand`, `quickLook`, `archive`) before falling back to built-in archive browsing or the default app

### Extended Archive Support (.tar, .7z, and More)

ArchiveActor now handles multiple formats beyond .zip.

- **Formats Supported**: `.zip`, `.tar`, `.tar.gz`, `.tar.bz2`, `.tar.xz`, `.7z`
- **List & Extract**: Browse archive contents without extracting; selective extraction
- **System Tools**: Uses `/usr/bin/tar` and `/usr/bin/7z` (no external dependencies)
- **Progressive Streaming**: File entries yield as they arrive; no wait for full scan
- **Transparent Browsing**: Archives appear as virtual folders; double-click to enter

### Full Spotlight Integration (MDQuery)

Search indexed filesystem at macOS Spotlight speed.

- **Fast Search**: System-wide search by filename, metadata, and indexed content
- **MDQuery Integration**: Leverages macOS Spotlight daemon for instant results  
- **Async Streaming**: Results yield progressively via `AsyncThrowingStream`
- **Metadata Extraction**: Access file size, modification date, content type from index
- **Whole-Volume Search**: Search any mounted volume or scoped directory

### AppleScript / JXA (`DOpus.sdef`)

Expose DOpus to external macOS automation tools via native `NSScriptCommand` handlers (`Sources/DOpusMacOS/Commands/AppleScriptCommands.swift`).

- **Standard Suite**: `name`, `frontmost`, `version`
- **DOpus Suite**: `copy files`, `move files`, `delete files`, `make directory`, `navigate`, and `search files`
- **Async Search**: `search files` suspends script execution cleanly while `SearchActor.searchSpotlight` completes

### AppIntents Integration

DOpus commands exposed to macOS Shortcuts, Siri, and Automations.

- **Shortcuts App**: Every DOpus command available as a Shortcuts action
- **Siri Support**: Voice control for common operations ("Open folder in DOpus")
- **Focus Filters**: Add DOpus automation to Focus modes and automations
- **Intents Included**: Copy, Move, Delete, Navigate, Search, Create Archive
- **Extensible**: New intents auto-available in Shortcuts without app restart

### Settings Panels (Expanded)

Two configuration sections wired in the macOS Settings window (`SettingsView.swift`).

- **File Types Panel**: Displays supported archive formats, adds custom rules (extension or filename glob) with actions (Open With App + app picker, Run Shell Command, Quick Look, Treat as Archive), and manages existing rules (enable/disable, priority reorder, delete) backed by `CoreFileTypeRulesStore`
- **Scripting Panel**: Manages global `{v:name}` environment variables backed by `CoreShellVariablesStore`, lists the implemented Shortcuts App Intents, and documents native `DOpus.sdef` AppleScript commands

## Phase 1–2 Features (Below)

## App Icon

Custom dual-pane glass app icon bundled as `Sources/DOpusMacOS/Resources/AppIcon.png`
(runtime Dock / ⌘-Tab icon via `Bundle.module`) and `Resources/AppIcon.icns` (packaged
`.app` bundles via `Makefile`), with a Core Graphics fallback renderer in `AppIcon.swift`.

## Tabs per Pane (⌘T / ⌘W / ⌘1–9)

Each pane now has an independent tab bar above the file list.

- **⌘T** opens a new tab in the active pane at the current directory.
- **⌘W** closes the active tab (if more than one is open; otherwise lets the system close the window).
- **⌘1–9** switch to tab number *n* in the active pane.
- Each tab maintains its own navigation history, selection, sort, and filter state.
- The tab bar shows the last path component of each tab's current directory; a × close button appears when there are multiple tabs.

## Favorites Sidebar (⌘B / View menu)

A collapsible 180 pt sidebar on the left edge of the window.

- **View > Show/Hide Favorites Sidebar** (⌘B) is the primary toggle; the toolbar
  `sidebar.left` button does the same.
- Preference is persisted via `@AppStorage("settings.showFavorites")` so the
  sidebar remembers its open/closed state across launches.

- **⌘B** or the toolbar sidebar button toggles the panel with animation.
- **+** in the sidebar header bookmarks the active pane's current folder.
- Right-clicking any favourite shows a contextual **Remove from Favorites** option.
- Clicking a favourite navigates the active pane to that path.
- Drag-to-reorder favourites within the list.
- Context menu on directory rows in the file list includes **Add to Favorites**.
- Favourites are persisted in `UserDefaults` key `settings.favorites`.

## Inline Rename (F2)

Pressing **F2** (or selecting **Rename** from the row context menu) replaces the
selected row's name cell with a `TextField` pre-filled with the current name.

- Press **Enter** to commit (calls `PaneViewModel.commitInlineRename()`).
- Press **Esc** to cancel with no changes.
- The field gains focus automatically when it appears.
- The NSEvent key monitor delegates to inline rename when a text field is focused,
  so Enter/Esc are never swallowed by the global shortcut dispatcher.

## Sort & Filter State Persistence

Quick-filter text, sort column, and sort direction are now stored on
`PaneViewModel` (`@Published var quickFilter`, `sortColumn`, `sortAscending`)
instead of local `@State` in `FileListPaneView`.

- State survives in-pane navigation (go back/forward/up does not reset filter).
- Tab switching retains each tab's individual sort/filter state independently.
- `PaneViewModel.displayedEntries` provides the filtered + sorted array.

## .app Bundle (make bundle)

A `Makefile` at the repo root assembles a minimal `.app` bundle from the
release binary.

```
make bundle   # swift build --scratch-path ~/Library/Caches/DOpus/build -c release → ~/Library/Caches/DOpus/Distribution/DOpus.app
make release  # swift build -c release (binary only)
make debug    # swift build (debug)
make run      # ./scripts/run-app.sh (existing dev launcher)
make clean    # rm -rf .build ~/Library/Caches/DOpus/build ~/Library/Caches/DOpus/Distribution/DOpus.app ./DOpus.app
```

`scripts/Info.plist` supplies the bundle metadata
(`CFBundleIdentifier = com.rvandlik.dopus`, LSMinimumSystemVersion 14.0, etc.).

## Path Bar Autocomplete

- Typing any absolute path in the address bar shows a floating dropdown of
  matching filesystem entries (case-insensitive, hidden files included).
- Directories get a trailing `/` — selecting one refreshes the list for that
  level so you can keep drilling down without pressing Enter.
- Selecting a file entry navigates to it immediately.
- **Keyboard**: ↓/↑ navigate the list; Enter confirms the highlighted item; Esc
  dismisses the dropdown.

## In-App Help (⌘⇧/)

- Help window opened via Help menu or ⌘⇧/ (`defaultSize: 920×640`).
- Searchable sidebar filtering 10 sections by title and feature/shortcut/token/CLI/MCP keywords:
  1. Getting Started
  2. Keyboard Shortcuts *(dynamic live view from `KeyBindingsStore` + full app/window table)*
  3. Navigation & Columns
  4. File Operations & Preview
  5. Transfers & Queue
  6. Batch Rename, Compare & Info
  7. Archives, Search & Network
  8. Button Bar & Shell Tokens *(complete `ParameterExpander` token reference)*
  9. Automation, CLI & AI (MCP) *(copyable MCP JSON config, 9 tools, CLI subcommands, App Intents, `DOpus.sdef`)*
  10. Settings, File Types & Sync *(iCloud sync & copyable `log stream` diagnostic command)*
- Reusable monospaced code blocks with one-click Copy button and live DOpus version footer.

## Keyboard Shortcuts (Customisable)

All shortcuts are customisable in Settings → Shortcuts. Click **Record** next to
any command, press the desired key combination, and it persists to UserDefaults.
**Reset** restores a single command; **Reset All** restores all defaults.

Default bindings (all now fire correctly, including bare F-keys and arrow keys):

| Key | Action |
|-----|--------|
| F2 | Rename selected item (inline) |
| F5 | Copy to other pane |
| F6 | Move to other pane |
| F7 | New Folder |
| ⌫  | Move to Trash |
| ↩  | Open selected (file → default app; folder → navigate) |
| Space | Quick Look |
| ⌘↑ | Navigate Up |
| ⌘\[ | Go Back |
| ⌘\] | Go Forward |
| ⌘T | New Tab (hardcoded) |
| ⌘W | Close Tab / window (hardcoded) |
| ⌘B | Toggle Favorites sidebar (hardcoded) |
| ⌘1–9 | Switch to tab N (hardcoded) |
| Tab | Toggle active pane (hardcoded, not reassignable) |

Selection commands (no default binding — assign in Settings if desired):
- Select All, Invert Selection, Select by Extension

## File Browsing

- Dual-pane layout with independent path/navigation state.
- Pinned `..` parent-folder row at the top of every directory listing (and archive view) for keyboard/double-click navigation up, independent of sort order and quick filter; omitted at `/`.
- Navigating into a folder highlights `..`; going up highlights the folder (or archive) you just exited.
- Per-pane back, forward, and up navigation.
- Double-click directory open.
- Folder picker to set pane path.

## File List UX

- Table columns: Name (always visible), Kind, Size (right-aligned), Modified, Git, plus optional hidden-by-default **Created**, **Extension**, and **Permissions** columns (and the Drag Handle column).
- **Customize columns**: Right-click any column header to show/hide columns, drag headers to reorder, drag dividers to resize, or manage/reset them in **Settings → Appearance** (`TableColumnsStore`, persisted across launches).
- **Click any column header to sort** — toggles ascending/descending; the active column shows a sort arrow. Sort state persists per-tab through navigation.
- **Resize columns** by dragging the divider between column headers.
- Quick filter by name/kind (text field above the table).
- Per-pane folder/file/bytes summary and selected-size summary.
- Double-click folder open respects the macOS system double-click interval.
- Row-level right-click context menu across the entire row (single and multi-selection) with Open, Quick Look, Open in Finder, Copy, Duplicate, Compress, Rename, Move to Trash, **Delete Permanently…** (with irreversible confirmation alert), and Copy Path.
- File rows include Quick Look action.
- Drag rows out of the app as file URLs.
- Drop files/folders into a pane to copy into that pane path.
- Context menu now includes Finder-like actions: Copy item reference, Duplicate, and Compress.

## Active Pane Model

- One pane is marked Active with visual emphasis.
- Tab toggles active pane and moves keyboard/table first-responder focus directly into the other pane's file list (selecting the first row if nothing is selected).
- Transfer operations execute from Active pane to the other pane.
- Space key on active pane opens Quick Look for the selected item.

## Transfer Engine

- Copy and Move operations.
- Conflict policies:
  - Ask (resolved in UI before transfer)
  - Overwrite
  - Skip
  - Rename (creates unique name, e.g. file (1).txt)
- Same-path guard prevents destructive source==destination operations.
- Progress reports mode/action/count and current item.
- Progress UI hides after completion/cancel/error.

## System and Diagnostics

- Live CPU and memory footer.
- Operation log in UI.
- JSONL debug event log.
- Local debug bridge on localhost:8787.

## Test Coverage (High Level)

- Directory listing behavior.
- Copy progress flow.
- Same-path guard behavior.
- Conflict policy behavior: overwrite, skip, rename.
- Move semantics and progress mode/action.

## Settings (macOS Sequoia Style)

- Native Settings window (⌘,) with persistent, modern sidebar navigation.
- Sidebar always visible on the left with 6 sections: General, Appearance, Transfers, Shortcuts, File Types, and Scripting.
- Detail area updates based on selected section, using grouped forms and modern SwiftUI styling.
- Matches the look and feel of macOS 15 Sequoia System Settings.
- All settings are persistent and live-wired to the UI.

## Bottom Button Bar (Total Commander Style)

- 10 function-key slots (F1–F10) spanning the full width at the bottom of the window.
- Default assignments: F2 Rename, F3 View (Quick Look), F4 Edit/Inspect (File Viewer), F5 Copy, F6 Move, F7 New Dir, F8 Delete.
- F1, F9, F10 displayed as blank/reserved slots, configurable for future commands.
- Each slot shows the Fn number at top-left and a centered command label.
- Hover highlight on active slots (accent color stroke).
- Button taps share the same `handleCommand()` dispatch path as keyboard shortcuts.
- Bar sits flush below the padded content area (no extra margin).

> Button bar is positioned above the CPU/memory status row.

- Button bar expanded to 4 rows with navigation, selection, and common-folder defaults.

- Button bar row count is configurable in Settings → Appearance (1–4 rows, persisted).

## Operations Queue System

- `FileOperation` model: kind, state, progress, items, output lines, timestamps
- `OperationsQueue` ViewModel: add/cancel/dismiss/dismissDone, task registry
- `CompactOperationStrip` (Tier 1): inline one-line status above CPU stats, expand chevron
- `OperationsDrawer` (Tier 2): full card list — progress bars, shell output, per-op cancel/dismiss
- `UserCommand` enum: `.pane(PaneCommand)` or `.shell(template:label:)` with {f}/{s}/{d} expansion
- Button bar slots now hold `UserCommand?` — supports future shell slot assignment
- DOpus-style parameter expansion: `{f}` `{F}` `{p}` `{P}` `{s}` `{d}`

## Portable App Bundle & iCloud Settings Sync

### make bundle / install / universal

- `make bundle` — builds a release `DOpus.app` with ad-hoc codesign. Share via AirDrop or zip; open with right-click → Open on any Mac.
- `make install` — same as bundle, then copies to `/Applications/`.
- `make universal` — builds arm64 + x86_64 and merges with `lipo`; one `.app` runs natively on Apple Silicon and Intel Macs.
- Host arch auto-detected via `uname -m` so the correct binary path is used.

### iCloud Settings Sync (SettingsSyncService)

Syncs user preferences and favorites across machines via iCloud Drive. No Apple Developer entitlements required — uses the regular iCloud Drive path synced by the OS `bird` daemon.

**File:** `~/Library/Mobile Documents/com~apple~CloudDocs/DOpus/dopus-settings.json`

- On launch: imports from cloud file if it is newer than the last import (first launch on a new machine auto-populates all settings).
- On any settings change: exports immediately.
- File watcher (`DispatchSource`): picks up changes pushed from another machine while the app is running.
- Synced: user preferences, favorites list, button bar layout, shell variables, file type rules, keyboard shortcuts, and per-pane table column customizations.
- Not synced: pane paths and sort orders (machine-specific state).
- `FavoritesStore` reloads automatically when cloud settings arrive.

## System Logging (os.Logger)

All subsystems emit to the macOS system log under subsystem `com.rvandlik.dopus`.
Watch live in Terminal:

```
log stream --predicate 'subsystem == "com.rvandlik.dopus"' --level info
```

| Category | Covers |
|---|---|
| `navigation` | Directory loads, back/forward, path changes |
| `file-system` | Copy, move, delete, rename, mkdir |
| `watcher` | FSEvents watch start/stop/change |
| `sync` | iCloud settings import/export/skip |
| `operations` | Queued/finished file operations |
| `debug-bridge` | TCP debug server connections |

All existing `DebugEventLogger` calls are automatically routed through `os.Logger` (debug level) regardless of `DOPUS_DEBUG` mode. The JSONL file at `/tmp/dopus-debug-events.jsonl` still requires `--debug` flag.

## Configurable Button Bar

All 40 button slots (4 rows × 10 columns) are now fully user-configurable and
bound to keyboard shortcuts: `F1`–`F10` (row 1), `⇧F1`–`⇧F10` (row 2),
`⌥F1`–`⌥F10` (row 3), and `⌃F1`–`⌃F10` (row 4). Both `F8` and `⌫` trigger
**Move to Trash** for single or multi-selected items.

**To edit a slot:** right-click any button → **Edit F{n}…**

The edit sheet provides:
- **Label** — text shown on the button face; "↑" fills it from the selected command name
- **Type:** None | Built-in | Shell
  - **Built-in** — pick any of the 14 internal `PaneCommand` actions (grouped by category)
  - **Shell** — enter a command template with token expansion:
    `{f}` filename · `{F}` all filenames · `{p}` path · `{P}` all paths · `{s}` source dir · `{d}` dest dir
- **Clear Slot** — empties the slot without closing
- Right-click also offers **Clear** and **Reset Row N to Defaults**

Row 1 ships with TC-style file-operation defaults (F2 Rename through F8 Delete).
Row 2 provides Up, Back, Forward, Open, Select All, Invert, and Same Extension.
Row 3 provides Home, Desktop, Documents, and Downloads navigation. Row 4
showcases shell integration with Terminal Here, List Files, Disk Usage, Git
Status, File Info, and SHA-256 commands. The examples are read-only, and their
output is captured in an automatically opened operations drawer except for
Terminal Here. Default buttons are color-coded by function, and persisted user
layouts are never replaced.

**Persistence:** slot layout is stored in `UserDefaults` (`settings.buttonBarSlots`)
and included in the iCloud Drive sync file — layout propagates to all machines automatically.

`ButtonSlot` and `PaneCommand` are `Codable`; `ButtonBarStore` is the single source of truth.

### Button Bar — Additional UX (May 2026)

**Per-row shortcut labels:** Each row now displays its actual modifier prefix in the button corner — `F1`–`F10` (row 1), `⇧F1`–`⇧F10` (row 2), `⌥F1`–`⌥F10` (row 3), `⌃F1`–`⌃F10` (row 4) — so rows are visually distinct.

**Custom color:** Edit sheet has a Color row (toggle + macOS ColorPicker). Chosen color is stored as `#RRGGBB` and used as a translucent tint on the button face.

**Run in Terminal window:** Shell-type slots have a "Run in new Terminal window" toggle. When on, the command opens in Terminal.app via `osascript` instead of running silently in the background.

**Fullscreen:** `window.collectionBehavior.insert(.fullScreenPrimary)` enables the fullscreen button when running as a plain binary.

### Button Bar — Layout polish (May 2026)

Command labels are now vertically and horizontally centred within each button (medium weight when a command is assigned). The key shortcut badge (`F1`, `⇧F3`, etc.) is a 7 pt monospaced label pinned to the top-left corner.

## Drive Strip

Now merged into the system status footer row. Previously a separate strip below the button bar (mirrors DOpus 4's bottom-right device gadgets):
- `^` — navigate active pane to parent directory
- `⌂` — navigate to home folder
- One button per mounted volume (updates automatically on mount/unmount)

## Button Bar — Navigate type

Button slots now support a fourth type: **Navigate**. The edit sheet shows:
- A path text field (supports `~` expansion)
- **Browse…** button to pick a folder via `NSOpenPanel`
- Quick-fill buttons: Home, Desktop, Documents, Downloads

Triggering the button navigates the active pane directly to the configured path.

## Search Engine (Phase 3b)

### Content Search
- Recursive regex-based file content search via **SearchActor**.
- Search results stream progressively as files are scanned.
- Results display filename, line number, matched line, and surrounding context.
- Click any result to navigate the active pane to that file.

### Integrated Search UI
- Search bar integrated into the file pane (toggled via 🔍 button next to quick filter).
- Hidden by default to keep the file list uncluttered.
- Click the magnifying glass icon to expand search pane (160pt height).
- Dividers visually separate search area from file list.
- Real-time search with progress indicator.
- Results list with context preview for content matches.
- Click any result to navigate to that file.
- Search collapses when user toggles the button again.

## Archive Support (Phase 3b)

### Archive Browsing
- Double-click any `.zip` file to browse its contents as a virtual folder.
- Archive contents appear as a read-only file list (extractable entries show normal icons).
- Status bar shows `[Archive]` label to indicate archive mode.
- Navigate back from archive returns to the parent directory.

### Archive Extraction
- Right-click on archive entries to extract to destination pane (or extract here).
- Uses `ZIPFoundation` for `.zip` archives and system tools for `.tar*` and `.7z` with Zip Slip protection.
- Supports browsing and selective extraction without overwriting existing items blindly.

### Supported Archive Formats (macOS)
- `.zip` — supported cross-platform via `ZIPFoundation`
- `.tar`, `.tar.gz`, `.tar.bz2`, `.tar.xz`, `.7z` — supported on macOS via `ArchiveActor` using `/usr/bin/tar` and `/usr/bin/7z` (see Phase 3 above)

## Shell Command Execution (Phase 2)

### Command Engine
- Execute shell commands with parameter expansion via **CommandEngineActor**.
- Token expansion: `{f}` (filename) · `{F}` (all filenames) · `{p}` (path) · `{P}` (all paths) · `{s}` (source dir) · `{d}` (dest dir) · `{n}` (basename) · `{e}` (extension) · `{b}` (basename without ext) · `{~}` (home dir) · `{v:varname}` (shell variable).
- Shell variables persisted globally via **CoreShellVariablesStore** (UserDefaults + iCloud sync).
- Command output captured to operations queue for progress tracking.
- Optional "Run in Terminal" mode: opens Terminal.app with the command.

### Button Bar Shell Integration
- Button slots support **Shell** type commands with arbitrary templates.
- Trigger shell commands via F-key button or custom shortcut.
- Output streams to the operations queue, visible in the operations drawer.
