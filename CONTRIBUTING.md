# Contributing to DOpus

Thank you for helping improve DOpus!

## Development Setup

1. Clone the repository and install the git hooks:
   ```bash
   git clone https://github.com/mErlin21-hub/dop.git
   cd dop
   ./scripts/install-git-hooks.sh
   ```
2. Always build and test outside iCloud Drive (via `Makefile` or `--scratch-path`):
   ```bash
   make debug
   make test
   ```
   Direct SwiftPM commands:
   ```bash
   swift build --scratch-path ~/Library/Caches/DOpus/build
   swift test --scratch-path ~/Library/Caches/DOpus/build
   ```

## Architecture Conventions

- **Targets:** `DOpusCore` (cross-platform domain library, no AppKit/UIKit dependency where avoidable), `DOpus` (macOS SwiftUI + AppKit), `dopus-cli` (CLI + stdio MCP), `DOpusPad` (iPadOS/iOS).
- **Concurrency:** Swift 6 strict concurrency (`0 errors, 0 warnings` across all 4 targets).
- **Isolation:** Keep tests and sandbox runs strictly isolated from real user files, `UserDefaults`, and iCloud sync (`DOPUS_SANDBOX_MODE=1`).

## Testing Before Opening a PR

Run every applicable verification layer:

1. **Unit tests:** `make test`
2. **Release build & signature:** `make clean-distribution && make bundle && codesign --verify --deep --strict ~/Library/Caches/DOpus/Distribution/DOpus.app`
3. **Live-app E2E sandbox suite:** `make e2e` *(after installing `/Applications/DOpus.app`)*
4. **Real GUI XCUITest suite:** `make ui-test`
5. **App Sandbox audit (when changing file/IPC/sync behavior):** `make sandbox-audit`

## Documentation & Commit Rules

Commits touching files under `Sources/` **must** also update relevant documentation (`README.md` or `docs/**/*.md`) and include the docs footer:

```text
Short imperative summary

- Bullet details of changes

Docs-Update: yes
Docs-Path: docs/features.md
```

Use `Docs-Update: no` only for non-source/pure-refactor commits that do not change documented behavior. Local hooks (`.githooks/pre-commit`, `.githooks/commit-msg`) and CI enforce this automatically.

## Localization

User-visible strings belong in `Resources/Localizable.xcstrings` (`en`, `de`, `es`, `fr`). Validate compilation after edits:

```bash
xcrun xcstringstool compile Resources/Localizable.xcstrings --output-directory /tmp/dopus-l10n-check && rm -rf /tmp/dopus-l10n-check
```
