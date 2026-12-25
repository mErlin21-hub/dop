# DOpus for macOS — Modern Implementation Plan
*Derived from DOpus 4 requirements. Built from scratch. Feels native, fast, and 2026.*

---

## Philosophy

> Preserve the **power** of DOpus 4. Replace everything else.

DOpus 4's value was never its AmigaOS-specific code — it was the **workflow model**: dual-pane navigation, a programmable button bar, command chaining, and deep automation. Every one of those ideas translates perfectly to modern macOS. We just need to implement them with the best tools available today.

**Principles:**
- **No legacy feel.** SwiftUI throughout. No NSWindow boilerplate exposed to users.
- **Apple Silicon first.** Optimised for M-series. No 32-bit, no Rosetta fallback.
- **Concurrency by default.** Every file operation is async. UI never blocks.
- **Metal for rendering.** File list is a Metal-backed view — scrolls at 120fps on ProMotion.
- **Automation is first-class.** Scriptable via Swift macros, Shortcuts, AppleScript, and CLI.
- **Composable commands.** The button bar and command system from DOpus 4 — rebuilt as a proper pipeline.

---

## Technology Stack

| Layer | Technology | Why |
|-------|-----------|-----|
| Language | **Swift 6** | Strict concurrency, Sendable, actors |
| UI Framework | **SwiftUI** | Declarative, adaptive, Retina/ProMotion native |
| File List Rendering | **Metal + MetalKit** | 120fps, GPU-accelerated list on large dirs |
| File System | **FileManager + NSURL** | APFS-aware, sandboxable |
| File Monitoring | **FSEvents via DispatchSource** | Real-time dir change notifications |
| Concurrency | **Swift Structured Concurrency (async/await, actors)** | No callback hell, cancellable |
| Drag & Drop | **NSDraggingSession + NSPasteboardItem** | Native macOS DnD |
| Scripting | **AppleScript (sdef) + JXA + Shortcuts** | Replaces ARexx |
| Hotkeys | **NSEvent.addGlobalMonitorForEvents** | System-wide hotkeys |
| Archives | **libarchive (via Swift wrapper)** | zip, tar, gz, bz2, xz, 7z, rar |
| Search | **MDQuery (Spotlight) + custom scanner** | Fast + deep |
| IPC | **XPC Services** | Sandboxed, crash-isolated sub-processes |
| Persistence | **SwiftData** | Buffer history, config, bookmarks |
| Distribution | **Mac App Store + Homebrew cask** | Notarised, auto-updated |

---

## Architecture: MVVM + Actor-Isolated Domain Layer

```
┌─────────────────────────────────────────────────────┐
│                    SwiftUI Views                    │  ← Declarative, no logic
│  DualPaneView  ButtonBarView  ToolbarView  Panels   │
└──────────────────────┬──────────────────────────────┘
                       │ @Observable ViewModels
┌──────────────────────▼──────────────────────────────┐
│               PaneViewModel (x2)                    │  ← Per-pane state
│      DirectoryViewModel  SelectionViewModel         │
│      CommandViewModel    SearchViewModel            │
└──────────────────────┬──────────────────────────────┘
                       │ async/await calls
┌──────────────────────▼──────────────────────────────┐
│           Domain Layer (Swift Actors)               │
│  FileSystemActor  CommandEngineActor                │
│  ArchiveActor     ScriptingBridgeActor              │
│  BufferCacheActor WatcherActor                      │
└──────────────────────┬──────────────────────────────┘
                       │ POSIX / Darwin APIs
┌──────────────────────▼──────────────────────────────┘
│              macOS System APIs                      │
│  FileManager  FSEvents  NSWorkspace  Metal  XPC     │
└─────────────────────────────────────────────────────┘
```

---

## Core Modules

### 1. File System Actor (`FileSystemActor`)

**Responsibilities:** All file I/O, directory reading, attribute fetching.

```swift
actor FileSystemActor {
    // Read directory with streaming — yields entries as they arrive
    func readDirectory(_ url: URL) -> AsyncThrowingStream<FileEntry, Error>

    // Copy with progress + cancellation
    func copy(_ sources: [URL], to destination: URL,
              conflictPolicy: ConflictPolicy,
              progress: ProgressHandler) async throws

    // Move, rename, delete — all async throws
    func move(_ sources: [URL], to destination: URL, ...) async throws
    func delete(_ urls: [URL], secure: Bool) async throws
    func rename(_ url: URL, to newName: String) async throws

    // Create
    func makeDirectory(at url: URL) async throws
    func makeLink(source: URL, destination: URL, symbolic: Bool) async throws
}
```

**Modern advantages over DOpus 4:**
- `AsyncThrowingStream` allows UI to render entries as they stream in — no wait for full scan.
- `URLResourceValues` batch-fetches size, dates, UTI, extended attributes in one syscall.
- APFS clones (`copyfile` with `COPYFILE_CLONE`) make "copy" nearly instant on same volume.
- Structured concurrency: cancellation propagates automatically through the task tree.

---

### 2. Dual Pane Model (`PaneViewModel`)

Mirrors `struct DirectoryWindow` but as a proper `@Observable` Swift class:

```swift
@Observable
final class PaneViewModel {
    var url: URL
    var entries: [FileEntry] = []
    var selection: Set<FileEntry.ID> = []
    var sortOrder: SortOrder = .nameAscending
    var separationMode: SeparationMode = .directoriesFirst
    var filterPattern: String = ""
    var scrollOffset: CGFloat = 0
    var isLoading: Bool = false
    var history: [URL] = []           // replaces DOpus buffer list
    var historyIndex: Int = 0

    func navigate(to url: URL) async
    func goBack() async
    func goForward() async
    func goParent() async
    func refresh() async
}
```

---

### 3. File Entry Model

```swift
struct FileEntry: Identifiable, Hashable, Sendable {
    let id: UUID
    var url: URL
    var name: String
    var isDirectory: Bool
    var isSymlink: Bool
    var size: Int64
    var creationDate: Date
    var modificationDate: Date
    var contentType: UTType          // replaces magic-bit filetype matching
    var isHidden: Bool
    var extendedAttributes: [String: Data]
    var tags: [String]               // macOS colour tags
    var icon: NSImage?               // lazy loaded
}
```

**UTType replaces magic-bit matching.** macOS's Uniform Type Identifiers provide deep type detection (by content, extension, and creator) without manual byte-scanning.

---

### 4. Command Engine (`CommandEngineActor`)

This is the heart of DOpus — the programmable command pipeline. Rebuilt as:

```swift
actor CommandEngineActor {
    // Execute a command by name with argument expansion
    func execute(_ command: Command, context: CommandContext) async throws -> CommandResult

    // Command chaining: run a sequence
    func executeChain(_ commands: [Command], context: CommandContext) async throws

    // Parameter expansion: {f}, {F}, {s}, {d}, {r}, etc.
    func expandParameters(_ template: String, context: CommandContext) async throws -> String
}

struct CommandContext {
    var sourcePaneViewModel: PaneViewModel
    var destPaneViewModel: PaneViewModel?
    var selectedEntries: [FileEntry]
    var variables: [String: String]    // {v} user variables
    var environment: [String: String]
}
```

**All 120 DOpus commands are reimplemented as `Command` enum cases** with associated values. External commands use `Process` (replacing AmigaOS `Execute`). Scripts use the scripting bridge.

---

### 5. Button Bar System

```swift
struct ButtonDefinition: Codable, Identifiable {
    var id: UUID
    var label: String
    var icon: String?              // SF Symbols name
    var commandTemplate: String    // e.g. "Copy {f} {d}"
    var functionType: FunctionType // internal / executable / script / shortcut
    var flags: CommandFlags        // async, reload, cdsource, etc.
    var keyEquivalent: KeyEquivalent?
}

struct ButtonBank: Codable {
    var rows: Int
    var columns: Int
    var buttons: [ButtonDefinition]
}
```

- Buttons stored as JSON via `SwiftData`.
- Drag to reorder, right-click to edit.
- Each button can hold a **command chain** — multiple commands separated by newlines, just like DOpus 4.
- Icons use **SF Symbols 6** — scalable, system-consistent.

---

### 6. File Watcher (`WatcherActor`)

Replaces DOpus 4's `NotifyRequest`:

```swift
actor WatcherActor {
    private var streams: [URL: DispatchSourceFileSystemObject] = [:]

    func watch(_ url: URL, handler: @Sendable @escaping (FSEvent) -> Void)
    func unwatch(_ url: URL)
}
```

Uses `FSEventStream` for directory monitoring — fires on any change (create, delete, rename, attribute change). Panes auto-refresh without user intervention, solving DOpus 4's auto-refresh quirks.

---

### 7. Archive Support (`ArchiveActor`)

Replaces `xad` library. Uses `libarchive` via a Swift C interop wrapper:

```swift
actor ArchiveActor {
    // Browse archive as if it's a directory
    func list(_ archiveURL: URL) async throws -> [ArchiveEntry]

    // Extract
    func extract(_ entries: [ArchiveEntry], from archiveURL: URL,
                 to destination: URL, password: String?) async throws

    // Create
    func create(at url: URL, format: ArchiveFormat,
                from sources: [URL]) async throws
}
```

Supported formats: zip, tar, tar.gz, tar.bz2, tar.xz, 7z, rar (read), iso.

---

### 8. Search System (`SearchActor`)

Two modes:
1. **Spotlight (MDQuery)** — instant, indexed, finds by name/content/metadata across the whole volume.
2. **Custom recursive scanner** — for unindexed locations, content regex, extended attributes.

```swift
actor SearchActor {
    func searchSpotlight(query: String, scope: URL) -> AsyncStream<FileEntry>
    func searchContent(pattern: String, in url: URL,
                       options: SearchOptions) -> AsyncThrowingStream<SearchMatch, Error>
}
```

---

### 9. Scripting Bridge (`ScriptingBridgeActor`)

Replaces ARexx. Three automation layers:

| Layer | Technology | Use case |
|-------|-----------|---------|
| **AppleScript** | `sdef` dictionary | Inter-app automation, existing scripts |
| **JXA** | JavaScript for Automation | Power users, programmable pipelines |
| **Shortcuts** | `AppIntents` | iOS-style automation, Focus filters |
| **CLI** | `dopus` command-line tool via XPC | Terminal integration, shell scripts |

The app exposes an `AppIntent` for every internal command — this means every DOpus command is available in Shortcuts, Spotlight, and Siri automatically.

---

### 10. Drag & Drop

```swift
// In FileListView
.draggable(FileEntry.self)                        // drag out
.dropDestination(for: FileEntry.self) { items, _ in
    // drop in — triggers copy/move based on modifier keys
}
.onDrag { ... }                                    // drag to Finder, Terminal, etc.
```

- Dragging **between panes** → move (with Option held → copy).
- Dragging **to Dock** → opens with that app.
- Dragging **to Terminal** → pastes full path.
- Receiving **from Finder** → paste-in operation.

---

## UI Design

### Layout

```
┌──────────────────────────────────────────────────────────────┐
│  Toolbar: [←][→][↑] [Path bar ──────────────] [⌕] [⚙]      │
├──────────────────────┬───────────────────────────────────────┤
│  LEFT PANE           │  RIGHT PANE                           │
│  📁 Name   Size Date │  📁 Name   Size Date                  │
│  ──────────────────  │  ────────────────────────────────────  │
│  📄 file.txt  4KB .. │  📁 Documents                         │
│  📁 Photos   --  ..  │  📄 readme.md  2KB ..                 │
│  📄 data.csv 12KB .. │  📄 data.json  8KB ..                 │
│  ...                 │  ...                                  │
│                      │                                       │
│  [status: 3 selected, 28KB]  │  [status: 1 dir, 4 files]    │
├──────────────────────┴───────────────────────────────────────┤
│  Button Bar (customisable, 2 rows × N cols)                  │
│  [Copy][Move][Delete][MakeDir][Search][Archive][…][…][…]     │
└──────────────────────────────────────────────────────────────┘
```

### Key UI Decisions

| Concern | Approach |
|---------|---------|
| **File list rendering** | `List` with lazy loading for small dirs; Metal-backed `Canvas` for 10,000+ entries |
| **Column layout** | Configurable columns: name, size, date modified, date created, kind, tags, permissions |
| **Sort** | Click column header; secondary sort with Option+click |
| **Filter** | Live filter bar (type-ahead) per pane — filters visible entries without leaving directory |
| **Icons** | `NSWorkspace.icon(forFile:)` async loaded; Quick Look thumbnails for images/PDFs |
| **Tags** | Colour tags shown as macOS dots; filterable |
| **Spacing** | Three density modes: Compact / Regular / Spacious |
| **Dark mode** | Full support — semantic colours, no hardcoded NSColor |
| **Retina** | All drawing in points; Metal handles pixel density |
| **ProMotion** | `CADisplayLink` / Metal render loop locked to display refresh rate |

---

## Concurrency Model

DOpus 4 used AmigaOS preemptive tasks. We use Swift structured concurrency:

```swift
// File operations run in a detached task, report progress via AsyncStream
func copyFiles(_ sources: [URL], to dest: URL) {
    let task = Task.detached(priority: .userInitiated) {
        for try await progress in fileSystemActor.copy(sources, to: dest, ...) {
            await MainActor.run { self.progress = progress }
        }
    }
    self.currentOperationTask = task   // store for cancellation
}

// Cancel:
func abort() { currentOperationTask?.cancel() }
```

- **Every pane reads its directory independently** — two panes scanning simultaneously doesn't block either.
- **File operations** are cancellable mid-stream via `Task.cancel()`.
- **UI always stays responsive** — the main actor only processes updates, never blocks.

---

## Configuration System

Replaces DOpus 4's `ConfigOpus` with a fully integrated Settings panel:

```swift
@Observable
final class AppConfiguration: Codable {
    // Display
    var columnLayout: [ColumnDefinition]
    var defaultSortOrder: SortOrder
    var separationMode: SeparationMode
    var showHiddenFiles: Bool
    var densityMode: DensityMode

    // Behaviour
    var confirmDelete: Bool
    var confirmOverwrite: Bool
    var deleteToTrash: Bool
    var autoRefresh: Bool
    var followSymlinks: Bool

    // Appearance
    var fontName: String
    var fontSize: CGFloat
    var accentColor: Color?

    // Button banks
    var buttonBanks: [ButtonBank]

    // Hotkeys
    var hotkeys: [HotkeyDefinition]

    // File types
    var fileTypeRules: [FileTypeRule]

    // Scripting
    var environmentVariables: [String: String]
}
```

Persisted via `SwiftData`. Exported/imported as JSON. Synced via iCloud (`NSUbiquitousKeyValueStore`).

---

## File Type System

Replaces the `FTYC_*` matching system. Uses UTType as the primary identifier, with a rule chain for custom actions:

```swift
struct FileTypeRule: Codable, Identifiable {
    var id: UUID
    var name: String
    var conditions: [MatchCondition]   // UTType, filename glob, magic bytes, size range
    var actions: [FileTypeAction]       // doubleClick, open with, custom command
    var priority: Int
}

enum MatchCondition: Codable {
    case contentType(UTType)
    case filenameGlob(String)
    case magicBytes(offset: Int, bytes: Data)
    case sizeRange(ClosedRange<Int64>)
    case dateRange(ClosedRange<Date>)
}

enum FileTypeAction: Codable {
    case openWith(bundleID: String)
    case runCommand(template: String)
    case quickLook
    case custom(CommandChain)
}
```

---

## Parameter Expansion Engine

Full replacement for DOpus 4's curly-bracket system:

| Token | macOS Implementation |
|-------|---------------------|
| `{f}` | Single selected filename |
| `{F}` | All selected filenames, space-separated, quoted |
| `{p}` | Single selected full path |
| `{P}` | All selected full paths |
| `{s}` | Source pane directory URL |
| `{d}` | Destination pane directory URL |
| `{v}` | User variable (stored in config) |
| `{r}` | Prompt user via `NSAlert` input dialog |
| `{q}` | Query current app state |
| `{n}` | Current volume name |
| `{e}` | File extension only |
| `{b}` | Basename without extension |
| `{~}` | Home directory |

Implemented as a recursive string parser in `CommandEngineActor.expandParameters()`.

---

## Hotkey System

```swift
struct HotkeyDefinition: Codable, Identifiable {
    var id: UUID
    var key: KeyEquivalent
    var modifiers: EventModifiers
    var commandTemplate: String
    var isGlobal: Bool       // if true: registered system-wide via NSEvent monitor
}
```

- **Local hotkeys**: handled by SwiftUI `.keyboardShortcut()` modifier.
- **Global hotkeys**: registered via `NSEvent.addGlobalMonitorForEvents(matching: .keyDown)`.
- Configurable via Settings → Hotkeys panel.
- No conflicts with system shortcuts (validated on save).

---

## Performance Targets

| Operation | Target | Method |
|-----------|--------|--------|
| Open directory (1,000 files) | < 100ms | `AsyncThrowingStream`, lazy icons |
| Open directory (100,000 files) | < 2s | Batch `URLResourceValues`, background fetch |
| Scroll 100,000 file list | 120fps | Metal-backed virtual list |
| Copy 10GB file | Real-time progress | `copyfile` + `COPYFILE_STATE_COPIED` polling |
| APFS same-volume copy | ~instant | `COPYFILE_CLONE` |
| Search 1M files (Spotlight) | < 500ms | `MDQuery` async |
| Archive 1GB zip | Non-blocking | `ArchiveActor` in XPC service |

---

## Project Structure

```
DOpus.xcodeproj
├── App/
│   ├── DOpusApp.swift               # @main, scene setup
│   └── AppConfiguration.swift       # @Observable config
├── Views/
│   ├── DualPaneView.swift           # root layout
│   ├── FileListView.swift           # per-pane file list
│   ├── ButtonBarView.swift          # customisable button bar
│   ├── PathBarView.swift            # breadcrumb / path input
│   ├── StatusBarView.swift          # selection counts, disk space
│   ├── FilterBarView.swift          # live type-ahead filter
│   ├── SearchPanel.swift            # search sidebar
│   └── Settings/                   # settings panels
├── ViewModels/
│   ├── PaneViewModel.swift
│   ├── CommandViewModel.swift
│   └── SearchViewModel.swift
├── Domain/
│   ├── Actors/
│   │   ├── FileSystemActor.swift
│   │   ├── CommandEngineActor.swift
│   │   ├── ArchiveActor.swift
│   │   ├── WatcherActor.swift
│   │   ├── SearchActor.swift
│   │   └── ScriptingBridgeActor.swift
│   ├── Models/
│   │   ├── FileEntry.swift
│   │   ├── ButtonDefinition.swift
│   │   ├── FileTypeRule.swift
│   │   ├── HotkeyDefinition.swift
│   │   └── CommandContext.swift
│   ├── Commands/
│   │   ├── Command.swift            # enum of all ~120 commands
│   │   ├── ParameterExpander.swift  # {f}, {F}, {s}, {d}, etc.
│   │   └── CommandFlags.swift
│   └── FileTypes/
│       ├── UTTypeExtensions.swift
│       └── FileTypeMatcher.swift
├── XPCServices/
│   └── ArchiveService/              # crash-isolated archive ops
├── CLI/
│   └── dopus/                       # command-line companion tool
├── Resources/
│   ├── Assets.xcassets
│   ├── DOpus.sdef                   # AppleScript dictionary
│   └── Localizable.xcstrings
└── Tests/
    ├── FileSystemActorTests.swift
    ├── CommandEngineTests.swift
    ├── ParameterExpanderTests.swift
    └── FileTypeMatcherTests.swift
```

---

## What We Drop from DOpus 4

| DOpus 4 Feature | Reason to Drop | Modern Replacement |
|-----------------|---------------|-------------------|
| Floppy disk copy / format | Hardware doesn't exist | — |
| Screen mode configuration | macOS manages screens | System Preferences |
| Custom screen depth (2/4/8 bit) | Retina is always 32-bit | — |
| Disk icon positioning (Workbench) | No Workbench on macOS | Finder handles this |
| ARexx scripting protocol | Amiga-specific IPC | Shortcuts + JXA + AppleScript |
| 68k assembly routines | ARM64 compiler handles this | Compiler intrinsics |
| Palette / pen management | Metal + Core Graphics | Automatic |
| Sprite/BOB animation system | UIKit/SwiftUI animations | `withAnimation`, Core Animation |
| Envoy networking (Amiga LAN) | Replaced by SMB/NFS | Finder network volumes |

---

## What We Add (Beyond DOpus 4)

| Feature | Benefit |
|---------|---------|
| **iCloud config sync** | Settings roam across Macs |
| **Quick Look panel** | Preview any file without opening it |
| **Spotlight integration** | Search entire Mac instantly |
| **Git status indicators** | Show modified/staged/untracked in file list |
| **macOS Tags** | First-class coloured tag support |
| **Split View / Stage Manager** | Works in macOS window management |
| **Touch Bar support** | Dynamic button bar on MacBook Pro (legacy) |
| **Menu Bar item** | Quick access without opening main window |
| **Shortcuts app integration** | Automate DOpus from any app or Focus filter |
| **Universal Clipboard** | Paste paths/files from iPhone via Handoff |
| **Retina Quick Look thumbnails** | Beautiful file previews at any zoom |

---

## Implementation Phases

### Phase 1 — Core (8 weeks)
- [ ] Project scaffolding (Swift 6, SwiftUI, Xcode)
- [ ] `FileEntry` model + `FileSystemActor` (read, copy, move, delete, rename)
- [ ] `PaneViewModel` with navigation, history, sort, filter
- [ ] `DualPaneView` + `FileListView` (basic columns, icons)
- [ ] `WatcherActor` (FSEvents auto-refresh)
- [ ] `PathBarView` + `StatusBarView`
- [ ] Basic drag & drop between panes

### Phase 2 — Command Engine (4 weeks)
- [ ] `CommandEngineActor` with all internal commands
- [ ] `ParameterExpander` (`{f}`, `{F}`, `{s}`, `{d}`, `{r}`, `{v}`)
- [ ] External command execution (`Process` + output capture)
- [ ] `ButtonBarView` with JSON-configured button banks
- [ ] Hotkey system (local + global)
- [ ] Progress HUD with cancellation

### Phase 3 — Advanced Features (4 weeks)
- [ ] `ArchiveActor` (libarchive: zip/tar/gz/7z)
- [ ] `SearchActor` (Spotlight + content scanner)
- [ ] File type rule system (`FileTypeMatcher`)
- [ ] `ScriptingBridgeActor` + `.sdef` AppleScript dictionary
- [ ] `AppIntents` for Shortcuts integration
- [ ] Settings panels (all config categories)

### Phase 4 — Polish (3 weeks)
- [ ] Metal-backed list for 10k+ file directories
- [ ] Git status integration
- [ ] iCloud config sync
- [ ] Quick Look panel
- [ ] Accessibility (VoiceOver, keyboard navigation)
- [ ] Localisation (English, French, German, Spanish)
- [ ] Code signing, notarisation, App Store submission

### Phase 5 — Ship & Expand

Phases 1–4 delivered a feature-complete macOS app (v0.5.1). Phase 5 splits into two
parallel tracks: getting the macOS app into users' hands, and bringing the iOS/iPadOS
app (`DOpusPad`) toward parity. Track 5A can ship independently of 5B.

#### Phase 5A — Ship macOS (release track)
- [x] Localisation pass: translate `Resources/Localizable.xcstrings` (FR, DE, ES)
- [x] Audit all user-facing strings are keyed (no hardcoded literals in Views)
- [x] Select Developer ID + notarization to preserve local process execution
- [x] Configure distribution signing without sandbox or runtime-exception entitlements
- [ ] Verify `Process` execution (git, shell, archive tools) in notarized build
- [ ] Code signing certificate + hardened runtime + library validation
- [x] Configure hardened runtime, signing verification, and `notarytool` workflow
- [ ] Complete notarisation run with Apple credentials
- [x] Privacy policy written and linked
- [ ] App Store screenshots, description, metadata
- [x] Disable debug bridge / debug features in Release builds
- [ ] Complete `docs/APP_STORE_SUBMISSION.md` checklist and submit

#### Phase 5B — iOS/iPadOS parity (`DOpusPad`)
Current state: adaptive dual-pane (iPad) / single-pane (iPhone) navigation with
security-scoped folder access, tabs, favorites, search, command actions, archive
support, Git status, file-type settings, touch button bar, operations bar/sheet, and drag and drop. Remaining parity work:
- [x] Configurable command engine button bar (touch-friendly `ButtonBarView` equivalent)
- [x] Archive browse/extract/create (`ArchiveActor`)
- [x] Content search (`SearchActor`)
- [x] Git status indicators (`GitStatusActor`)
- [x] File-type rules (`FileTypeMatcher`)
- [x] App Intents / Shortcuts navigation surface on iOS
- [x] Settings screens (favorites, shell variables, file types)
- [x] Tab bar and favorites sidebar (adaptive)
- [x] Operations drawer
- [x] Drag & drop between panes (iPad `NSItemProvider`)
- [x] Test coverage for iOS-specific view models and bridges

#### Phase 5C — Quality (cross-cutting)
- [x] Expand automated tests toward `CommandEngineActor` and `WatcherActor`
- [x] Performance validation on 10k+ file directories
- [ ] Accessibility audit (VoiceOver) on both platforms

---

## First File to Write

```swift
// FileEntry.swift — the foundation everything else builds on
import Foundation
import UniformTypeIdentifiers
import AppKit

struct FileEntry: Identifiable, Hashable, Sendable {
    let id: UUID = UUID()
    let url: URL
    var name: String { url.lastPathComponent }
    var isDirectory: Bool
    var isSymlink: Bool
    var isHidden: Bool
    var size: Int64
    var modificationDate: Date
    var creationDate: Date
    var contentType: UTType
    var tags: [String]
}
```

Then `FileSystemActor.swift`, then `PaneViewModel.swift`, then the view.
