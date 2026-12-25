# DOpus (macOS SwiftUI)

Native macOS rewrite of a dual-pane file manager, built with Swift and SwiftUI.

## Quick Start

- Build: `make debug` (or `swift build --scratch-path ~/Library/Caches/DOpus/build`)
- Test (unit): `make test` (or `swift test --scratch-path ~/Library/Caches/DOpus/build`)
- Test (live app E2E sandbox): `make e2e` — runs `/Applications/DOpus.app` on invented `/tmp` fixtures with zero changes to real files, preferences, or iCloud sync
- Test (XCUITest GUI clicks & keystrokes): `make ui-test` — drives real UI interactions in `/tmp` sandbox fixtures
- Test (App Sandbox audit): `make sandbox-audit` — probes a separate `com.apple.security.app-sandbox` bundle without affecting `/Applications/DOpus.app`
- Interactive sandbox playground: `make sandbox` — opens DOpus pointed at disposable invented folders
- Build note: builds stage under `~/Library/Caches/DOpus/build` to avoid iCloud Drive metadata breaking codesign.
- Run app: `./scripts/run-app.sh` (or `make run`)
- Optional debug run (bridge/logging enabled): `./scripts/run-app.sh --debug`
- Debug bridge smoke check (requires debug run): `./scripts/smoke-debug-bridge.sh`
- Install companion CLI: `make install-cli` (links `/Applications/DOpus.app/Contents/Helpers/dopus` → `/usr/local/bin/dopus`)

## AI Agent / MCP Integration

DOpus bundles a stdio MCP server so AI agents (Antigravity, Claude, Cursor, Codex, etc.) can read your live dual-pane context, steer panes, run Spotlight searches, inspect checksums/tags, compare directories, preview batch renames for human approval, and queue cancellable transfers:

```json
{
  "mcpServers": {
    "dopus": {
      "command": "/Applications/DOpus.app/Contents/Helpers/dopus",
      "args": ["mcp"]
    }
  }
}
```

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
