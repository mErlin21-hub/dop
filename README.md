<div align="center">

<img src="docs/assets/app-icon-256.png" width="128" height="128" alt="DOpus app icon" />

# DOpus

**A native macOS dual-pane file manager built with Swift 6 & SwiftUI — inspired by Directory Opus 4 and Total Commander, designed for power users and AI agents.**

[![Release](https://img.shields.io/github/v/release/mErlin21-hub/dop?include_prereleases&style=flat-square&color=0A84FF)](https://github.com/mErlin21-hub/dop/releases)
[![macOS 14+](https://img.shields.io/badge/macOS-14%2B%20Sonoma-0A84FF?style=flat-square&logo=apple&logoColor=white)](https://www.apple.com/macos/)
[![Swift 6](https://img.shields.io/badge/Swift-6.0-F05138?style=flat-square&logo=swift&logoColor=white)](https://swift.org/)
[![Universal](https://img.shields.io/badge/Arch-Apple%20Silicon%20%26%20Intel-34C759?style=flat-square)](Makefile)
[![Tests](https://img.shields.io/badge/Unit%20Tests-182%20passing-2EA44F?style=flat-square)](Tests/DOpusTests)
[![MCP Server](https://img.shields.io/badge/MCP-9%20tools-6E56CF?style=flat-square)](#ai-agent--mcp-integration)
[![Zero Telemetry](https://img.shields.io/badge/Telemetry-Zero-1F6FEB?style=flat-square)](docs/PRIVACY.md)
[![License: MIT](https://img.shields.io/badge/License-MIT-yellow?style=flat-square)](LICENSE)

[Features](#feature-showcase) · [Install & Build](#install--build) · [AI & MCP](#ai-agent--mcp-integration) · [Shortcuts](#keyboard-shortcuts) · [Architecture](#architecture) · [Roadmap](#roadmap) · [Docs](docs/README.md)

<br />

<img src="docs/assets/screenshot-main.png" alt="DOpus dual-pane file manager for macOS" width="900" />

</div>

---

## Why DOpus?

Classic dual-pane muscle memory (`F5` copy, `F6` move, `Tab` switch pane, `⌘⇧R` batch rename, `⌘D` compare) rebuilt from scratch as a fast, native macOS application with **zero Electron**, **zero telemetry**, and **first-class AI-agent automation**:

- **Dual-Pane Commander** — Independent tabs, pinned `..` parent row, active/target model, and instant `Tab` keyboard focus handoff.
- **Streaming Transfers** — 1 MB chunked copy/move with live byte progress, atomic overwrites, `EXDEV` cross-volume moves, conflict resolution, and `Esc` cancel.
- **Built-in Power Tools** — Multi-rename with two-phase swap & undo, SHA-256 compare & sync, Get Info (`chmod` / `xattr` / tags / hashes), Branch View, and Feed to Pane.
- **Native macOS + Git** — Live Git status badges, in-process Quick Look (`QLPreviewPanel`), Spotlight (`NSMetadataQuery`), Finder Tags, and Bonjour/NetFS network mounting.
- **AI-Agent Ready** — Bundled `dopus` CLI, stdio **MCP server (9 tools)** over a user-private `0600` Unix socket, Shortcuts App Intents, and native AppleScript (`DOpus.sdef`).
- **Privacy-First & Synced** — No developer servers or analytics; preferences, shortcuts, button bar, and rules roam automatically via your own iCloud Drive.

---

## Feature Showcase

<table align="center">
  <tr>
    <td align="center" width="50%">
      <img src="docs/assets/screenshot-compare.png" alt="Recursive Compare & Sync Panes" width="440" /><br />
      <sub><strong>Compare &amp; Sync Panes (⌘D)</strong> — recursive subfolders, exclude globs, SHA-256 &amp; mirror mode</sub>
    </td>
    <td align="center" width="50%">
      <img src="docs/assets/screenshot-diff.png" alt="Side-by-Side Text Diff Viewer" width="440" /><br />
      <sub><strong>Side-by-Side Text Diff (⌘⌥D)</strong> — aligned line diffs, ignore whitespace/case &amp; ⌥↑/⌥↓ navigation</sub>
    </td>
  </tr>
  <tr>
    <td align="center" colspan="2">
      <img src="docs/assets/screenshot-inspector.png" alt="Get Info Inspector with chmod, tags, xattr, and SHA-256" width="540" /><br />
      <sub><strong>Get Info Inspector (⌘I)</strong> — live 3×3 POSIX <code>chmod</code>, Finder tags, extended attributes &amp; SHA-256/MD5 checksums</sub>
    </td>
  </tr>
</table>

| Category | Capabilities |
|---|---|
| **Dual-Pane & Tabs** | Side-by-side panes with independent history, tabs (`⌘T` / `⌘W` / `⌘1–9`), Favorites sidebar (`⌘B`), pinned `..` parent row, quick filter, independent left/right column widths (9 columns: Name, Kind, Size, Modified, Git, Created, Extension, Permissions, Tags) |
| **Rapid Navigation** | Path bar autocomplete, **Directory Hotlist (`⌘J`)** combining Favorites / Recent (MRU 20) / Locations / Volumes, Drive Strip with live mount/unmount updates, **Show Hidden Files (`⌘⇧.`)** |
| **Search & Branch View** | Dual-mode inline search (**Spotlight filename** & **recursive literal/regex content**), **Feed to Pane** (load matches as a live virtual list for bulk operations), and **Branch View (`⌘⇧B`)** to flatten nested subfolders |
| **File Operations** | Streaming copy (`F5`) / move (`F6`) with Ask / Overwrite / Skip / Rename policies, optional SHA-256 verification, MB/s speed limit, sequential FIFO queue, Split / Combine (`.001`/`.002` + `.sha256`), `⌘`-drag move, drag-out to Finder, same-folder guard, inline rename (`F2`), Move to Trash (`F8` / `⌫`), Delete Permanently, Duplicate, Compress (`.zip`), recursive folder sizes (`⇧Space`) |
| **Preview & Inspector** | Native in-process **Quick Look (`Space` / `F3`)**, built-in **Text / Hex / Image Viewer (`F4`)**, and **Get Info Inspector (`⌘I`)** with 3×3 POSIX `chmod` matrix, octal validation, Finder Tags, `xattr`, and streaming SHA-256 / MD5 verification |
| **Batch Rename & Compare** | **Multi-Rename (`⌘⇧R`)** with `[N]` `[E]` `[C]` `[P]` tokens, plain/regex Find & Replace, case transforms, APFS case-safe conflict checks, two-phase cyclic swap & Undo; **Compare & Sync Panes (`⌘D`)** with recursive subfolders, exclude globs, mirror mode, optional SHA-256 verification, and one-click sync; **Side-by-Side Text Diff (`⌘⌥D`)** |
| **Archives & Network** | **Writable `.zip` & nested archive browsing** (atomic staged add/remove/rename/mkdir with CRC verification) plus read-only virtual browsing & Zip-Slip-safe extraction for `.tar`, `.tar.gz`/`.tgz`, `.tar.bz2`, `.tar.xz`, and `.7z`; **Browse Network (`⌘K`)** with Bonjour LAN discovery (SMB/AFP/WebDAV), native NetFS mount, eject, and recent servers |
| **Button Bar & Shell** | **4 × 10 programmable button bar** (`F1–F10`, `⇧`, `⌥`, `⌃`) with multi-line command chaining, interactive `{r:Prompt}` inputs, quote-aware shell escaping (`{f}` `{F}` `{p}` `{P}` `{s}` `{d}` `{v:name}`), custom tints, and collapsible **Interactive Command Bar (`⌘⇧L`)** |
| **Settings & L10n** | 6-section Sequoia-style Settings (`⌘,`), custom File Type Rules (extension/glob → app/shell/QL/archive), SF Symbols / Native Icons / Quick Look Thumbnails, optional AppKit menu bar quick-access icon, **iCloud Drive sync**, and **EN / DE / ES / FR** localization |
| **Companion Targets** | Shared `DOpusCore` library powering macOS (`DOpus`), CLI (`dopus-cli`), and iPadOS/iOS (`DOpusPad`) |

---

## Install & Build

### Download Pre-Built App (macOS 14+ Universal)

Download `DOpus-0.9.5.1.dmg` and `DOpus-0.9.5.1.dmg.sha256` from [GitHub Releases](https://github.com/mErlin21-hub/dop/releases), verify the checksum, and drag `DOpus.app` into `/Applications`:

```bash
shasum -a 256 -c DOpus-0.9.5.1.dmg.sha256
```

> **Gatekeeper note (pre-release):** `DOpus-0.9.5.1.dmg` is **ad-hoc signed** (not yet Developer ID notarized). On first launch, macOS Gatekeeper may warn; clear the quarantine attribute with:
>
> ```bash
> xattr -cr /Applications/DOpus.app
> ```
>
> *(Alternatively, use Right-Click → Open or System Settings → Privacy & Security → Open Anyway.)*

### Prerequisites
- macOS **14.0 Sonoma** or later (Apple Silicon or Intel)
- Xcode / Swift **6.0+** command-line tools

### Build & Install Locally

```bash
# Build & run unit tests (builds outside iCloud Drive)
make debug
make test

# Build Release app bundle, install to /Applications/DOpus.app, and create DMG
make clean-distribution
make install
make dmg

# Optional: link companion CLI into /usr/local/bin/dopus
make install-cli
```

> **Note:** All builds stage under `~/Library/Caches/DOpus/build` (and distribution artifacts under `~/Library/Caches/DOpus/Distribution`) so iCloud Drive extended attributes never invalidate code signatures.

### Developer ID Signing & Notarization

```bash
make clean-distribution
make bundle
make sign SIGN_IDENTITY="Developer ID Application: Your Name (TEAMID)"
make dmg
make notarize SIGN_IDENTITY="Developer ID Application: Your Name (TEAMID)" NOTARY_PROFILE="DOpus-notary"
```

See [docs/APP_STORE_SUBMISSION.md](docs/APP_STORE_SUBMISSION.md) for the full signing checklist and empirically verified App Sandbox compatibility matrix.

---

## AI Agent & MCP Integration

DOpus ships a bundled stdio **Model Context Protocol (MCP)** server inside `DOpus.app/Contents/Helpers/dopus`. Connect any MCP-compatible client (Antigravity, Claude, Cursor, Codex, etc.):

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

### MCP Tools (9)

| Tool | Description |
|---|---|
| `dopus_get_context` | Live left/right pane paths, active pane, selections, tabs, running ops, and mounted network shares |
| `dopus_navigate` | Navigate left, right, or active pane and optionally select a specific file |
| `dopus_compare` | Compare two directories (optional SHA-256 verification and live UI sheet) |
| `dopus_search` | Spotlight filename search or recursive content search |
| `dopus_inspect` | Metadata, recursive folder size, permissions, tags, `xattr`, SHA-256/MD5 |
| `dopus_archive` | List, Zip-Slip-safe extract, or create `.zip` archives |
| `dopus_batch_rename_preview` | Dry-run batch rename preview with conflict detection + optional GUI review |
| `dopus_transfer` | Safe copy/move — queues in DOpus's Operations Drawer when running so you can `Esc`-cancel |
| `dopus_quicklook` | Toggle the native Quick Look panel inside the running DOpus window |

### Companion CLI & AppleScript

```bash
# Inspect live dual-pane state as JSON
dopus context

# Navigate both panes and select a file
dopus open ~/Projects ~/Downloads --select README.md

# Spotlight / content search, compare, inspect, archive
dopus search "needle" --in ~/Projects --mode content
dopus compare ./dir-a ./dir-b --checksum
dopus inspect ./archive.zip --hash

# Native AppleScript (DOpus.sdef)
osascript -e 'tell application "DOpus" to navigate to (POSIX file "/tmp") pane 1'
```

Live UI actions communicate over a user-private (`0600`) Unix domain socket at `~/Library/Caches/DOpus/dopus.sock` with `getpeereid` UID verification (override with `DOPUS_IPC_SOCKET`).

---

## Keyboard Shortcuts

<details>
<summary><strong>Click to expand shortcut cheat sheet</strong></summary>

| Shortcut | Action |
|---|---|
| `Tab` | Switch active pane & focus file list |
| `F2` | Inline rename |
| `Space` / `F3` | Toggle native Quick Look panel |
| `F4` | Built-in File Viewer (Text / Hex / Image) |
| `F5` / `F6` | Copy / Move to opposite pane |
| `F7` | New Folder |
| `F8` / `⌫` | Move to Trash |
| `⇧F1–F10` / `⌥F1–F10` / `⌃F1–F10` | Button Bar rows 2–4 |
| `⌘T` / `⌘W` / `⌘1–9` | New tab / Close tab / Switch tab |
| `⌘B` | Toggle Favorites sidebar |
| `⌘J` | Open Directory Hotlist |
| `⌘K` | Browse Network popover |
| `⌘D` | Compare & Sync Panes |
| `⌘⌥D` | Compare selected files (Side-by-Side Text Diff) |
| `⌘I` | Get Info Inspector |
| `⌘⇧R` | Batch Multi-Rename |
| `⌘⇧B` | Toggle Branch View |
| `⌘⇧L` | Toggle Interactive Command Bar |
| `⌘⇧.` | Show / Hide hidden files |
| `⇧Space` | Calculate folder sizes |
| `Esc` | Cancel running transfer / Exit Branch View or Search Feed |
| `⌘,` / `⌘⇧/` | Settings / In-App Help |

All file-operation shortcuts are customizable in **Settings → Shortcuts**.

</details>

---

## Architecture

DOpus is a Swift 6 multi-target SwiftPM package with a single external dependency (`ZIPFoundation`):

```mermaid
flowchart TB
    subgraph UI["Apps & Automation"]
        MAC["DOpus (macOS SwiftUI + AppKit)"]
        CLI["dopus-cli (CLI + stdio MCP)"]
        PAD["DOpusPad (iPadOS / iOS)"]
        AS["AppleScript (DOpus.sdef) & App Intents"]
    end

    subgraph CORE["DOpusCore (Cross-Platform Library)"]
        VM["ViewModels: PaneViewModel · TabbedPane · OperationsQueue · Stores"]
        ACT["Actors: FileSystem · Archive · Search · GitStatus · CommandEngine · Watcher"]
        ENG["Engines: BatchRename · DirectoryCompare · FileInspector · FileTypeMatcher"]
        IPC["IPC & Sync: DOpusIPC (0600) · MCPServerEngine · SettingsSyncService"]
    end

    MAC --> VM
    MAC --> AS
    AS --> MAC
    PAD --> VM
    CLI --> IPC
    CLI --> ENG
    CLI --> ACT
    IPC --> MAC
    VM --> ACT
    VM --> ENG
```

### 4-Layer Verification

Every change can be validated end-to-end without touching real user files, preferences, or iCloud settings (`DOPUS_SANDBOX_MODE=1`):

| Layer | Command | What It Verifies |
|---|---|---|
| **1. Unit Tests** | `make test` | 182 Swift/XCTest checks across actors, engines, IPC, MCP, stores, and performance |
| **2. Live App E2E** | `make e2e` | Real `/Applications/DOpus.app` on `/tmp` fixtures: CLI, all 9 MCP tools, Spotlight, AppleScript, UI sheets, menu bar health, strict isolation |
| **3. Real GUI XCUITest** | `make ui-test` | 11 automated UI tests driving real clicks, typing, shortcuts, Help, Settings, Compare, Inspector, and Copy |
| **4. App Sandbox Audit** | `make sandbox-audit` | Empirical matrix on a separate `com.apple.security.app-sandbox` bundle (4 allowed, 4 blocked, 0 errors) |

---

## Roadmap

- [x] **v0.9.5 & Pre-1.0 Polish** — Dual-pane core, Batch Rename, Compare & Sync, Get Info, Archives, Search, Network, CLI, 9-tool MCP, AppleScript, 4-layer test suite
- [x] **Phase A** — New minimalist app icon, Feed to Pane, Branch View (`⌘⇧B`), Directory Hotlist (`⌘J`), Interactive Command Bar (`⌘⇧L`)
- [x] **Phase B** — Recursive directory sync, exclude filters, mirror mode, side-by-side text diff (`⌘⌥D`)
- [x] **Phase C** — Writable `.zip` archives, nested archive browsing, streaming SHA-256 copy verification, speed limit, sequential queue, split/combine files
- [ ] **Phase D** — Built-in SFTP / FTP / FTPS remote pane transport with Keychain credentials

---

## Documentation & Policies

- [Documentation Index](docs/README.md) · [Built Features](docs/features.md) · [Architecture](docs/architecture.md) · [Operations & Debug Bridge](docs/operations.md)
- [Changelog](CHANGELOG.md) · [Contributing](CONTRIBUTING.md) · [Security Policy](SECURITY.md) · [Privacy Policy](docs/PRIVACY.md)
- [Distribution & Signing Guide](docs/APP_STORE_SUBMISSION.md) · [Agent Context Map](docs/agent-context.md) · [MIT License](LICENSE)

---

## Commit Policy

Source changes require accompanying documentation updates and a commit footer (`Docs-Update: yes|no` and `Docs-Path: <path>` when `yes`), enforced by local git hooks (`./scripts/install-git-hooks.sh`) and CI.
