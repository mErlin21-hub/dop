# Architecture

## Main Layers

### App and Views

- App entry: Sources/DOpus/DOpus.swift
- Main shell: Sources/DOpus/Views/ContentView.swift
- Pane UI: Sources/DOpus/Views/FileListPaneView.swift

Responsibilities:

- Compose dual-pane interface.
- Track active pane and transfer orchestration.
- Present conflict resolution UI for Ask policy.
- Surface operation and debug status.

### View Models

- Pane state and navigation: Sources/DOpus/ViewModels/PaneViewModel.swift
- System stats polling: Sources/DOpus/ViewModels/SystemStatsViewModel.swift

Responsibilities:

- Navigation/history state per pane.
- Entry loading and selection management.
- CPU and memory telemetry updates.

### Domain

- File operations actor: Sources/DOpus/Domain/Actors/FileSystemActor.swift
- Models:
  - FileEntry
  - CopyProgress
  - TransferMode
  - ConflictPolicy

Responsibilities:

- Isolated filesystem operations (list/copy/move).
- Conflict policy application.
- Progress stream emission and error mapping.

### Debug Infrastructure

- Event logger: Sources/DOpus/Debug/DebugEventLogger.swift
- TCP debug bridge: Sources/DOpus/Debug/DebugBridgeServer.swift

Responsibilities:

- Structured JSONL event logging.
- Lightweight command endpoint for runtime control/inspection.

## Data Flow

1. User interacts with pane UI.
2. ContentView resolves active/inactive direction.
3. Transfer request starts through FileSystemActor.
4. Actor emits progress updates asynchronously.
5. UI updates progress/log and refreshes panes.
6. Debug events are recorded throughout.
