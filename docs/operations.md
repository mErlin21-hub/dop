# Operations and Workflows

## Build and Run

- Build: `swift build`
- Test: `swift test`
- Run app: `swift run DOpus`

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
