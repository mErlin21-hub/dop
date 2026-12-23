# DOpus (macOS SwiftUI)

Native macOS rewrite of a dual-pane file manager, built with Swift and SwiftUI.

## Quick Start

- Build: `make debug` (or `swift build --scratch-path ~/Library/Caches/DOpus/build`)
- Test: `make test` (or `swift test --scratch-path ~/Library/Caches/DOpus/build`)
- Build note: builds stage under `~/Library/Caches/DOpus/build` to avoid iCloud Drive metadata breaking codesign.
- Run app: `./scripts/run-app.sh` (or `make run`)
- Optional debug run (bridge/logging enabled): `./scripts/run-app.sh --debug`
- Debug bridge smoke check (requires debug run): `./scripts/smoke-debug-bridge.sh`

## Documentation

- Docs index: [docs/README.md](docs/README.md)
- Architecture: [docs/architecture.md](docs/architecture.md)
- Built features: [docs/features.md](docs/features.md)
- Debug bridge and operations: [docs/operations.md](docs/operations.md)
- Agent quick context: [docs/agent-context.md](docs/agent-context.md)
- Privacy policy: [docs/PRIVACY.md](docs/PRIVACY.md)

## Commit Policy

Documentation updates are required when source files change.
Commit messages also require a docs footer.

- Local pre-commit hook enforces source-to-doc updates.
- Local commit-msg hook enforces docs footer format.
- CI also enforces the same rule on pull requests.

Hook setup:

- Run: `./scripts/install-git-hooks.sh`

Required commit footer:

- `Docs-Update: yes|no`
- `Docs-Path: <path>` when `Docs-Update: yes`

Template:

- Commit message template: `.gitmessage`
- Feature docs checklist: `docs/templates/feature-doc-checklist.md`
