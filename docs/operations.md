# Operations and Workflows

## Build and Run

- Build: `swift build`
- Test: `swift test`
- Run app: `swift run DOpus`

Recommended stable run:

- `./scripts/run-app.sh`

Optional debug run (bridge + event log enabled):

- `./scripts/run-app.sh --debug`
- `./scripts/smoke-debug-bridge.sh`

Debug mode toggle:

- `DOPUS_DEBUG=1` enables debug bridge and JSONL event logging.
- Default mode keeps debug disabled to reduce runtime overhead.

## Interaction Shortcuts

- `Tab`: switch active pane.
- `Space`: Quick Look selected item in active pane.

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
