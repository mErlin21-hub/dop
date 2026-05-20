# Agent Context Map

This page is optimized for coding agents to reduce search time.

## Primary Entry Points

- App entry: Sources/DOpus/DOpus.swift
- Shell/orchestration: Sources/DOpus/Views/ContentView.swift
- Pane UI: Sources/DOpus/Views/FileListPaneView.swift

## Transfer Logic

- Actor implementation: Sources/DOpus/Domain/Actors/FileSystemActor.swift
- Progress model: Sources/DOpus/Domain/Models/CopyProgress.swift
- Transfer mode/policy: Sources/DOpus/Domain/Models/TransferModels.swift

## Pane State

- Pane view model: Sources/DOpus/ViewModels/PaneViewModel.swift

## Debug and Test

- Debug server: Sources/DOpus/Debug/DebugBridgeServer.swift
- Event log: Sources/DOpus/Debug/DebugEventLogger.swift
- Tests: Tests/DOpusTests/DOpusTests.swift

## Expected Invariants

- Transfer direction uses Active pane as source and opposite pane as destination.
- Same-path transfer is rejected.
- Ask policy must be resolved before transfer starts.
- Source changes should come with Tests and docs updates.
