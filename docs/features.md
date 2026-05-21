# Built Features (Current)

## App Icon

Custom "Two Panes" icon rendered at runtime via Core Graphics — no `.app` bundle
or asset catalogue needed. Shown in Dock and ⌘-Tab switcher automatically.
Design: two white file-list panels on a deep-indigo → vivid-blue squircle
gradient, with a bidirectional transfer arrow between them.

## Path Bar Autocomplete

- Typing any absolute path in the address bar shows a floating dropdown of
  matching filesystem entries (case-insensitive, hidden files included).
- Directories get a trailing `/` — selecting one refreshes the list for that
  level so you can keep drilling down without pressing Enter.
- Selecting a file entry navigates to it immediately.
- **Keyboard**: ↓/↑ navigate the list; Enter confirms the highlighted item; Esc
  dismisses the dropdown.

## In-App Help (⌘⇧/)

- Help window opened via Help menu or ⌘⇧/.
- Sidebar with five sections: Getting Started, Keyboard Shortcuts, Navigation,
  File Operations, Transfers & Conflicts.
- **Keyboard Shortcuts section is fully dynamic** — reads from KeyBindingsStore
  live, so custom bindings appear immediately without restarting or reopening.
- Navigation, File Operations, and Transfers sections also inline the user's
  current binding for each relevant command.

## Keyboard Shortcuts (Customisable)

All shortcuts are customisable in Settings → Shortcuts. Click **Record** next to
any command, press the desired key combination, and it persists to UserDefaults.
**Reset** restores a single command; **Reset All** restores all defaults.

Default bindings:

| Key | Action |
|-----|--------|
| F2 | Rename selected item |
| F5 | Copy to other pane |
| F6 | Move to other pane |
| F7 | New Folder |
| ⌫  | Move to Trash |
| ↩  | Open selected (file → default app; folder → navigate) |
| Space | Quick Look |
| ⌘↑ | Navigate Up |
| ⌘\[ | Go Back |
| ⌘\] | Go Forward |
| Tab | Toggle active pane (hardcoded, not reassignable) |

Selection commands (no default binding — assign in Settings if desired):
- Select All, Invert Selection, Select by Extension

## File Browsing

- Dual-pane layout with independent path/navigation state.
- Per-pane back, forward, and up navigation.
- Double-click directory open.
- Folder picker to set pane path.

## File List UX

- Table columns: Name, Kind, Size, Modified.
- Quick filter by name/kind.
- Sort controls and direction toggle.
- Per-pane folder/file/bytes summary and selected-size summary.
- Double-click folder open respects the macOS system double-click interval.
- Row-level right-click context menu with Open, Open in Finder, Rename, Move to Trash, and Copy Path.
- File rows include Quick Look action.
- Drag rows out of the app as file URLs.
- Drop files/folders into a pane to copy into that pane path.
- Context menu now includes Finder-like actions: Copy item reference, Duplicate, and Compress.

## Active Pane Model

- One pane is marked Active with visual emphasis.
- Tab toggles active pane.
- Transfer operations execute from Active pane to the other pane.
- Space key on active pane opens Quick Look for the selected item.

## Transfer Engine

- Copy and Move operations.
- Conflict policies:
  - Ask (resolved in UI before transfer)
  - Overwrite
  - Skip
  - Rename (creates unique name, e.g. file (1).txt)
- Same-path guard prevents destructive source==destination operations.
- Progress reports mode/action/count and current item.
- Progress UI hides after completion/cancel/error.

## System and Diagnostics

- Live CPU and memory footer.
- Operation log in UI.
- JSONL debug event log.
- Local debug bridge on localhost:8787.

## Test Coverage (High Level)

- Directory listing behavior.
- Copy progress flow.
- Same-path guard behavior.
- Conflict policy behavior: overwrite, skip, rename.
- Move semantics and progress mode/action.

## Settings (macOS Sequoia Style)

- Native Settings window (⌘,) with persistent, modern sidebar navigation.
- Sidebar always visible on the left, with minimal icons and text for each section (General, Appearance, Transfers, Advanced).
- Detail area updates based on selected section, using grouped forms and modern SwiftUI styling.
- Matches the look and feel of macOS 15 Sequoia System Settings.
- All settings are persistent and live-wired to the UI.
