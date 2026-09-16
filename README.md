# DOpus (macOS SwiftUI)

Native macOS rewrite of a dual-pane file manager, built with Swift and SwiftUI.

## Quick Start

- Build: `swift build`
- Test: `swift test`
- Run app: `swift run DOpus`
- Stable detached run (no debug overhead): `./scripts/run-app.sh`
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

<!-- v0.1 -->

<!-- v0.1.1 -->

<!-- v0.1.2 -->

<!-- v0.1.3 -->

<!-- v0.1.4 -->

<!-- v0.1.5 -->

<!-- v0.1.5a -->

<!-- v0.1.6 -->

<!-- v0.1.7 -->
