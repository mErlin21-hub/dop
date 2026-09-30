# Operations and Workflows

## Build and Run

- Build: `swift build`
- Test: `swift test`
- Run app: `swift run DOpus`
- Local bundle: `make bundle`
- Developer ID release: build with `make bundle`, then run
	`make notarize SIGN_IDENTITY="Developer ID Application: Your Name (TEAMID)"`

Packaging stages generated artifacts under
`~/Library/Caches/DOpus/Distribution` and strips extended metadata before signing,
keeping iCloud Drive metadata from invalidating the bundle signature.

Launch and packaging scripts ask SwiftPM for its current product directory, so
toolchain changes cannot leave them running or bundling an older binary.

Recommended stable run:

- `./scripts/run-app.sh`

`run-app.sh` builds into `~/Library/Caches/DOpus/build` (override with
`DOPUS_BUILD_DIR`) because iCloud Drive re-adds Finder metadata to build
products inside the repo, which makes ad-hoc codesigning fail.

Optional debug run (bridge + event log enabled):

- `./scripts/run-app.sh --debug`
- `./scripts/smoke-debug-bridge.sh`

Debug mode toggle:

- In debug builds, `DOPUS_DEBUG=1` enables the debug bridge and JSONL event logging.
- Default mode keeps debug disabled to reduce runtime overhead.
- Release builds always disable debug mode, regardless of the environment.

## Interaction Shortcuts

- `Tab`: switch active pane.
- `Space`: Quick Look selected item in active pane.
- `Return`: open selected folder in the active pane.
- Double-click a folder: navigate into it.

## Context Menu

Right-click on a row for native file actions:

- Open / Open Folder
- Open in Finder
- Copy item reference
- Duplicate
- Compress
- Rename
- Move to Trash
- Copy Path
- Quick Look (files)

## Drag and Drop

- Drag one or more rows out of a pane as file URLs.
- Drop files/folders into either pane to copy into that pane's current path.
- Drop transfer uses current conflict policy handling (Ask/Overwrite/Skip/Rename).

## Debug Bridge

Endpoint:

- localhost:8787

Common commands:

- dumpState
- openPath
- copy
- move
- cancelCopy
- setConflictPolicy
- selectByName
- tailLog

Expected direction behavior:

- copy/move execute Active pane -> Inactive pane.

## CI Gates

Pull request gates include:

- source change requires test change
- source change requires docs change

## Code Architecture Notes

- File mutations (rename, duplicate, moveToTrash, compress) route through `FileSystemActor` to keep all filesystem I/O off the main thread.
- Shell commands in `executeShell()` use `terminationHandler` + `withCheckedThrowingContinuation` — never `waitUntilExit()` — to avoid blocking Swift cooperative threads.
- `SettingsSyncService.cloudURL` is a pure computed property; directory creation is done explicitly in `startSync()` and `exportToCloud()`.
- Conflict detection uses `FileSystemActor.conflicts()` in both manual and drag-and-drop transfer paths.
- `PaneViewModel.compress()` is non-blocking: uses `terminationHandler` on the ditto process instead of `waitUntilExit()`.
- Settings conflict policy changes sync live to the transfer UI via `onChange(of: defaultConflictPolicy)`.
- `DebugEventLogger` reuses a single `ISO8601DateFormatter` instance per actor; log file I/O is dispatched to a detached task.

## Local Commit Gate

Install local hooks:

- `./scripts/install-git-hooks.sh`

Pre-commit behavior:

- If staged source files changed under Sources/, commit must include docs updates in docs/ or README.md.

Commit message behavior:

- Commit messages must include `Docs-Update: yes|no`.
- If `Docs-Update: yes`, include `Docs-Path: ...` footer line(s).
- Commit template `.gitmessage` is configured automatically by `install-git-hooks.sh`.

Checklist template:

- `docs/templates/feature-doc-checklist.md`
