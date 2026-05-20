# Operations and Workflows

## Build and Run

- Build: `swift build`
- Test: `swift test`
- Run app: `swift run DOpus`

## Interaction Shortcuts

- `Tab`: switch active pane.
- `Space`: Quick Look selected item in active pane.

## Context Menu

Right-click on a row for native file actions:

- Open / Open Folder
- Open in Finder
- Rename
- Move to Trash
- Copy Path
- Quick Look (files)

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
